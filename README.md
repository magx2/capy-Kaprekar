# Kaprekar's Routine

Kaprekar's routine is a simple iterative algorithm for four-digit numbers that usually converges to **6174**, known as **Kaprekar's constant**.

## How It Works

Start with any four-digit number that contains at least two different digits.

For each iteration:

1. Arrange the digits in descending order.
2. Arrange the digits in ascending order.
3. Subtract the smaller number from the larger number.
4. Repeat the process using the result.

Leading zeros must be preserved so that every value is treated as a four-digit number.

## Example

Starting with `3524`:

```text
5432 - 2345 = 3087
8730 - 0378 = 8352
8532 - 2358 = 6174
7641 - 1467 = 6174
```

Once the algorithm reaches `6174`, it remains there:

```text
7641 - 1467 = 6174
```

## Valid Input

The starting value must:

* contain exactly four digits when leading zeros are included;
* contain at least two different digits;
* be between `0000` and `9999`.

Examples of valid input:

```text
3524
1000
0027
9831
```

Examples of invalid input:

```text
0000
1111
5555
9999
```

Numbers whose digits are all identical immediately produce `0000`:

```text
1111 - 1111 = 0000
```

They therefore never reach `6174`.

## Properties

* Every valid four-digit starting number reaches `6174`.
* The process takes no more than seven iterations.
* `6174` is a fixed point of the algorithm.
* Leading zeros are significant during digit sorting.

## Background

The routine was discovered by Indian mathematician **D. R. Kaprekar**.

The number `6174` is called Kaprekar's constant because repeatedly applying this operation to almost any four-digit number eventually produces it.

## License

This project is available under the MIT License.
