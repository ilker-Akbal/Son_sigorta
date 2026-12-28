extends RefCounted
## Exact unsigned decimal amounts, including balances beyond signed 64-bit.
## One digit of carry per step keeps the bounded rate/time operations in int64.
## Only the display layer may abbreviate an amount.

const MAX_FACTOR := 922337203685477580


static func valid(value: Variant) -> bool:
	if not value is String or value.is_empty() or (value.length() > 1 and value[0] == "0"):
		return false
	for i in value.length():
		var code: int = value.unicode_at(i)
		if code < 48 or code > 57:
			return false
	return true


static func cmp(a: String, b: String) -> int:
	if a.length() != b.length():
		return signi(a.length() - b.length())
	return 0 if a == b else (-1 if a < b else 1)


static func add(a: String, b: String) -> String:
	if a == "0":
		return b
	if b == "0":
		return a
	var carry := 0
	var result := ""
	for i in range(1, maxi(a.length(), b.length()) + 1):
		if i <= a.length():
			carry += a.unicode_at(a.length() - i) - 48
		if i <= b.length():
			carry += b.unicode_at(b.length() - i) - 48
		result = String.chr(48 + carry % 10) + result
		carry = int(carry >= 10)
	return "1" + result if carry else result


static func max_zero_diff(a: String, b: String) -> String:
	return sub(a, b) if cmp(a, b) > 0 else "0"


static func sub(a: String, b: String) -> String:
	assert(cmp(a, b) >= 0)
	if b == "0":
		return a
	var borrow := 0
	var result := ""
	for i in range(1, a.length() + 1):
		var digit := a.unicode_at(a.length() - i) - 48 - borrow
		if i <= b.length():
			digit -= b.unicode_at(b.length() - i) - 48
		borrow = int(digit < 0)
		result = String.chr(48 + digit + 10 * borrow) + result
	return _canonical(result)


static func mul(a: String, b: int) -> String:
	assert(b >= 0 and b <= MAX_FACTOR)
	if a == "0" or b == 0:
		return "0"
	var result := ""
	var carry := 0
	for i in range(a.length() - 1, -1, -1):
		var digit := (a.unicode_at(i) - 48) * b + carry
		result = String.chr(48 + digit % 10) + result
		@warning_ignore("integer_division")
		carry = digit / 10
	return str(carry) + result if carry else result


static func divmod_small(a: String, b: int) -> Array:
	assert(b > 0 and b <= MAX_FACTOR)
	var result := ""
	var remainder := 0
	for i in a.length():
		remainder = remainder * 10 + a.unicode_at(i) - 48
		@warning_ignore("integer_division")
		result += String.chr(48 + remainder / b)
		remainder %= b
	return [_canonical(result), remainder]


static func _canonical(value: String) -> String:
	var index := 0
	while index < value.length() - 1 and value.unicode_at(index) == 48:
		index += 1
	return value.substr(index)


static func twice(value: String, rank: int) -> String:
	# 2^59 is below the single-digit carry bound.
	while rank >= 59:
		value = mul(value, 1 << 59)
		rank -= 59
	return mul(value, 1 << rank) if rank else value


static func mul_big(a: String, b: String) -> String:
	if a.length() < b.length():
		return mul_big(b, a)
	if b.length() <= 17:
		return mul(a, b.to_int())
	if a == "0" or b == "0":
		return "0"
	var left := _limbs(a)
	var right := _limbs(b)
	var product := PackedInt64Array()
	product.resize(left.size() + right.size())
	for i in left.size():
		var carry := 0
		for j in right.size():
			var part := product[i + j] + left[i] * right[j] + carry
			product[i + j] = part % 100000000
			@warning_ignore("integer_division")
			carry = part / 100000000
		product[i + right.size()] = carry
	var result := ""
	for k in range(product.size() - 1, -1, -1):
		result += "%08d" % product[k]
	return _canonical(result)


static func _limbs(value: String) -> PackedInt64Array:
	var chunks := PackedInt64Array()
	for end in range(value.length(), 0, -8):
		chunks.append(value.substr(maxi(0, end - 8), mini(end, 8)).to_int())
	return chunks
