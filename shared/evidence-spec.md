# Canonical evidence encoding

Evidence uses `InsuranceEvaluator.Evidence.v1` followed by a big-endian `uint32`
observation count. Each observation is encoded in this order:

1. UTF-8 source byte length (`uint32`), then source bytes
2. latitude (`int64`, two's-complement big-endian)
3. longitude (`int64`, two's-complement big-endian)
4. observation timestamp (`uint64`, Unix seconds, big-endian)
5. rainfall (`uint64`, non-negative millimetres, big-endian)
6. UTF-8 unit byte length (`uint32`), then unit bytes
7. UTF-8 freshness byte length (`uint32`), then freshness bytes

Rows must be strictly ordered by the bytewise lexicographic value of their
complete encoded row. Duplicate rows are invalid. Empty strings are valid and
encode as a zero length; production validation may reject them semantically.
All lengths and numeric values must fit their declared widths. The digest is
Ethereum Keccak-256 of the resulting bytes, not NIST SHA3-256.
