#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');

if (process.argv.length !== 4) {
    console.error('Usage: _test-runner.js <generated-dir> <results-dir>');
    process.exit(2);
}

const generatedDir = path.resolve(process.argv[2]);
const resultsDir = path.resolve(process.argv[3]);

function unsafeRun(value) {
    while (value && (typeof value.unsafe_run === 'function' || typeof value.unsafeRun === 'function')) {
        value = typeof value.unsafe_run === 'function' ? value.unsafe_run() : value.unsafeRun();
    }
    return value;
}

function flatten(value) {
    value = unsafeRun(value);
    if (value == null) return [];
    return Array.isArray(value) ? value.flatMap(flatten) : [value];
}

function field(value, ...names) {
    for (const name of names) {
        if (value != null && Object.prototype.hasOwnProperty.call(value, name)) return value[name];
    }
    return undefined;
}

function assertionsOf(value) {
    value = unsafeRun(value);
    if (value == null) {
        return [{ result: false, message: 'Test returned no assertions', type: 'TestRunner' }];
    }
    if (Array.isArray(value)) return value.flatMap(assertionsOf);
    if (Array.isArray(value.assertions)) {
        return value.assertions.map(assertion => unsafeRun(typeof assertion === 'function' ? assertion() : assertion));
    }
    if (typeof value.succeeded === 'function') {
        return [{ result: Boolean(value.succeeded()), message: value.message || '', type: value.type || 'Assertion' }];
    }
    if (Object.prototype.hasOwnProperty.call(value, 'result')) return [value];
    return [{ result: false, message: `Unsupported assertion result: ${String(value)}`, type: 'TestRunner' }];
}

function runCase(testCase) {
    const started = process.hrtime.bigint();
    try {
        const body = field(testCase, 'body', 'assert_supplier');
        const assertions = assertionsOf(typeof body === 'function' ? body() : field(testCase, 'result'))
            .map(assertion => ({
                result: Boolean(field(assertion, 'result')),
                message: String(field(assertion, 'message') || ''),
                type: String(field(assertion, 'type') || 'Assertion'),
            }));
        return finishResult(testCase, assertions, assertions.find(assertion => !assertion.result), started);
    } catch (error) {
        const failure = {
            result: false,
            message: error && error.stack ? error.stack : String(error),
            type: 'Error',
        };
        return finishResult(testCase, [], failure, started);
    }
}

function finishResult(testCase, assertions, failure, started) {
    const durationMs = Math.max(0, Math.round(Number(process.hrtime.bigint() - started) / 1_000_000));
    return { name: String(field(testCase, 'name')), assertions, failure, durationMs };
}

function xml(value) {
    return String(value)
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;')
        .replace(/'/g, '&apos;');
}

function teamCity(value) {
    return String(value)
        .replace(/\|/g, '||')
        .replace(/'/g, "|'")
        .replace(/\n/g, '|n')
        .replace(/\r/g, '|r')
        .replace(/\[/g, '|[')
        .replace(/]/g, '|]');
}

function teamCityMessage(event, attributes) {
    const payload = Object.entries(attributes)
        .map(([name, value]) => `${name}='${teamCity(value)}'`)
        .join(' ');
    console.log(`##teamcity[${event} ${payload}]`);
}

function writeReport(testFile, results) {
    const fileName = String(field(testFile, 'file_name', 'fileName', 'path'));
    const failures = results.filter(result => result.failure).length;
    const assertions = results.reduce((total, result) => total + result.assertions.length, 0);
    const elapsed = results.reduce((total, result) => total + result.durationMs, 0) / 1000;
    const cases = results.map(result => {
        const start = `  <testcase name="${xml(result.name)}" classname="${xml(fileName)}" assertions="${result.assertions.length}" time="${result.durationMs / 1000}" file="${xml(fileName)}" line="0">`;
        if (!result.failure) return `${start}</testcase>`;
        return `${start}<failure message="${xml(result.failure.message)}" type="${xml(result.failure.type)}">${xml(result.failure.message)}</failure></testcase>`;
    }).join('');
    const report = `<testsuite name="${xml(fileName)}" tests="${results.length}" failures="${failures}" errors="0" skipped="0" assertions="${assertions}" time="${elapsed}" timestamp="${new Date().toISOString()}">${cases}</testsuite>\n`;
    const normalized = fileName.replace(/^\/+/, '').replace(/\//g, '.');
    fs.writeFileSync(path.join(resultsDir, `TEST-${normalized}.xml`), report);
}

try {
    const runtime = require(path.join(generatedDir, 'capy', 'test', 'CapyTestRuntime.js'));
    const testFiles = flatten(runtime.gatherTests());
    let failed = 0;
    let total = 0;
    fs.mkdirSync(resultsDir, { recursive: true });
    for (const testFile of testFiles) {
        const fileName = String(field(testFile, 'file_name', 'fileName', 'path'));
        const results = [];
        teamCityMessage('testSuiteStarted', { name: fileName });
        for (const testCase of flatten(field(testFile, 'test_cases', 'testCases'))) {
            const testName = String(field(testCase, 'name'));
            teamCityMessage('testStarted', { name: testName });
            const result = runCase(testCase);
            results.push(result);
            total++;
            if (result.failure) {
                failed++;
                console.error(`FAIL ${fileName} :: ${result.name}: ${result.failure.message}`);
                teamCityMessage('testFailed', { name: result.name, message: result.failure.message });
            } else {
                console.log(`PASS ${fileName} :: ${result.name}`);
            }
            teamCityMessage('testFinished', { name: result.name, duration: result.durationMs });
        }
        teamCityMessage('testSuiteFinished', { name: fileName });
        writeReport(testFile, results);
    }
    console.log(`${total - failed}/${total} tests passed`);
    process.exitCode = failed === 0 ? 0 : 1;
} catch (error) {
    console.error(error && error.stack ? error.stack : String(error));
    process.exitCode = 2;
}
