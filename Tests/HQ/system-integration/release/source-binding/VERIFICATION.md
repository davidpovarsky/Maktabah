# Integrated R1 source binding
Product source: 5abf96f6ea7c9961bfe807d140cafffdfd9b1eb4.
Input binding commit: 2c0716053186631582226932d81a9e6fcdff42d4.

The unchanged canonical source-binding verifier passed on the real Mac checkout for all 372 product-delta records. The original full-v32, full-v40, Study controller and PERF01 frozen-input checks then passed using the existing Python 3.12 interpreter.

The first Windows attempt is retained. It failed at an exact Hanlin input byte check because checkout CRLF differed from the committed LF blob. Restoring that one working file from its exact Git blob, without changing the validator, resolved the contract check.

The first Mac result is retained. Its source-binding check passed; the other four checks stopped at Python 3.9's missing hashlib.file_digest API. The second Mac result reruns only those four unchanged checks with Python 3.12 and references the first canonical pass.

These are source/input checks. App compilation, hosted tests, UI tests, performance measurements and TestFlight remain NOT_RUN in this evidence.
