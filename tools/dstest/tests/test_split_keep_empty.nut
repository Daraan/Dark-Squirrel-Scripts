// DScript.SplitKeepEmpty: split() that keeps empty tokens, for fields addressed by position (T-117, T-104).

local function Same(got, want, msg) {
	AssertEq(got.len(), want.len(), msg + ": token count")
	foreach (i, w in want)
		AssertEq(got[i], w, msg + ": token " + i)
}

DTest("SplitKeepEmpty: one separator keeps leading, interior and trailing empties", function () {
	Same(::DScript.SplitKeepEmpty("a,b,c", ","), ["a", "b", "c"], "plain")
	Same(::DScript.SplitKeepEmpty("a,,b", ","), ["a", "", "b"], "interior")
	Same(::DScript.SplitKeepEmpty(">a>b", ">"), ["", "a", "b"], "leading")
	Same(::DScript.SplitKeepEmpty("a>", ">"), ["a", ""], "trailing")
	Same(::DScript.SplitKeepEmpty(">>", ">"), ["", "", ""], "only separators")
	Same(::DScript.SplitKeepEmpty("abc", ","), ["abc"], "no separator")
	Same(::DScript.SplitKeepEmpty("", ","), [""], "empty string")
})

DTest("SplitKeepEmpty: a separator set splits at each of its characters", function () {
	Same(::DScript.SplitKeepEmpty("a,b\nc", ",\n"), ["a", "b", "c"], "two separators")
	Same(::DScript.SplitKeepEmpty("{x=1}", "{=}"), ["", "x", "1", ""], "leading and trailing")
	Same(::DScript.SplitKeepEmpty("a,\nb", ",\n"), ["a", "", "b"], "adjacent separators")
})
