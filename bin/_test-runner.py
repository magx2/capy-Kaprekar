#!/usr/bin/env python3
import html
import importlib
import importlib.util
import pathlib
import sys
import time
import traceback


if len(sys.argv) != 3:
    print("Usage: _test-runner.py <generated-dir> <results-dir>", file=sys.stderr)
    sys.exit(2)

GENERATED_DIR = pathlib.Path(sys.argv[1]).resolve()
RESULTS_DIR = pathlib.Path(sys.argv[2]).resolve()


def unsafe_run(value):
    while value is not None:
        runner = getattr(value, "unsafe_run", None) or getattr(value, "unsafeRun", None)
        if not callable(runner):
            return value
        value = runner()
    return value


def flatten(value):
    value = unsafe_run(value)
    if value is None:
        return []
    if isinstance(value, list):
        return [nested for item in value for nested in flatten(item)]
    return [value]


def field(value, *names, default=None):
    for name in names:
        if isinstance(value, dict) and name in value:
            return value[name]
        if hasattr(value, name):
            return getattr(value, name)
    return default


def preload_test_modules():
    for source in GENERATED_DIR.rglob("*.test.py"):
        module_name = str(source.relative_to(GENERATED_DIR).with_suffix("")).replace("/", ".").replace("\\", ".")
        spec = importlib.util.spec_from_file_location(module_name, source)
        if spec is None or spec.loader is None:
            raise ImportError(f"Cannot load generated test module {source}")
        module = importlib.util.module_from_spec(spec)
        sys.modules[module_name] = module
        spec.loader.exec_module(module)


def assertions_of(value):
    value = unsafe_run(value)
    if value is None:
        return [{"result": False, "message": "Test returned no assertions", "type": "TestRunner"}]
    if isinstance(value, list):
        return [assertion for item in value for assertion in assertions_of(item)]
    assertions = field(value, "assertions")
    if isinstance(assertions, list):
        return [unsafe_run(assertion() if callable(assertion) else assertion) for assertion in assertions]
    succeeded = getattr(value, "succeeded", None)
    if callable(succeeded):
        return [{"result": bool(succeeded()), "message": field(value, "message", default=""), "type": field(value, "type", default="Assertion")}]
    if field(value, "result") is not None:
        return [value]
    return [{"result": False, "message": f"Unsupported assertion result: {value}", "type": "TestRunner"}]


def run_case(test_case):
    started = time.perf_counter()
    try:
        body = field(test_case, "body", "assert_supplier")
        value = body() if callable(body) else field(test_case, "result")
        assertions = [{
            "result": bool(field(assertion, "result", default=False)),
            "message": str(field(assertion, "message", default="")),
            "type": str(field(assertion, "type", default="Assertion")),
        } for assertion in assertions_of(value)]
        failure = next((assertion for assertion in assertions if not assertion["result"]), None)
    except Exception:
        assertions = []
        failure = {"result": False, "message": traceback.format_exc(), "type": "Error"}
    duration_ms = max(0, round((time.perf_counter() - started) * 1000))
    return {
        "name": str(field(test_case, "name")),
        "assertions": assertions,
        "failure": failure,
        "duration_ms": duration_ms,
    }


def write_report(test_file, results):
    file_name = str(field(test_file, "file_name", "fileName", "path"))
    failures = sum(1 for result in results if result["failure"])
    assertions = sum(len(result["assertions"]) for result in results)
    elapsed = sum(result["duration_ms"] for result in results) / 1000
    cases = []
    for result in results:
        start = (
            f'  <testcase name="{html.escape(result["name"], quote=True)}" '
            f'classname="{html.escape(file_name, quote=True)}" assertions="{len(result["assertions"])}" '
            f'time="{result["duration_ms"] / 1000}" file="{html.escape(file_name, quote=True)}" line="0">'
        )
        if result["failure"]:
            message = html.escape(result["failure"]["message"], quote=True)
            failure_type = html.escape(result["failure"]["type"], quote=True)
            cases.append(f'{start}<failure message="{message}" type="{failure_type}">{message}</failure></testcase>')
        else:
            cases.append(f"{start}</testcase>")
    report = (
        f'<testsuite name="{html.escape(file_name, quote=True)}" tests="{len(results)}" failures="{failures}" '
        f'errors="0" skipped="0" assertions="{assertions}" time="{elapsed}" '
        f'timestamp="{time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())}">{"".join(cases)}</testsuite>\n'
    )
    normalized = file_name.lstrip("/").replace("/", ".")
    RESULTS_DIR.joinpath(f"TEST-{normalized}.xml").write_text(report, encoding="utf-8")


def teamcity(value):
    return (str(value).replace("|", "||").replace("'", "|'").replace("\n", "|n")
            .replace("\r", "|r").replace("[", "|[").replace("]", "|]"))


def teamcity_message(event, **attributes):
    payload = " ".join(f"{name}='{teamcity(value)}'" for name, value in attributes.items())
    print(f"##teamcity[{event} {payload}]", flush=True)


def main():
    sys.path.insert(0, str(GENERATED_DIR))
    preload_test_modules()
    runtime = importlib.import_module("capy.test.CapyTestRuntime")
    test_files = flatten(runtime.gatherTests())
    failed = 0
    total = 0
    RESULTS_DIR.mkdir(parents=True, exist_ok=True)
    for test_file in test_files:
        file_name = str(field(test_file, "file_name", "fileName", "path"))
        results = []
        teamcity_message("testSuiteStarted", name=file_name)
        for test_case in flatten(field(test_file, "test_cases", "testCases")):
            test_name = str(field(test_case, "name"))
            teamcity_message("testStarted", name=test_name)
            result = run_case(test_case)
            results.append(result)
            total += 1
            if result["failure"]:
                failed += 1
                print(f'FAIL {file_name} :: {result["name"]}: {result["failure"]["message"]}', file=sys.stderr)
                teamcity_message("testFailed", name=result["name"], message=result["failure"]["message"])
            else:
                print(f'PASS {file_name} :: {result["name"]}')
            teamcity_message("testFinished", name=result["name"], duration=result["duration_ms"])
        teamcity_message("testSuiteFinished", name=file_name)
        write_report(test_file, results)
    print(f"{total - failed}/{total} tests passed")
    return 0 if failed == 0 else 1


try:
    sys.exit(main())
except Exception:
    traceback.print_exc()
    sys.exit(2)
