##		--/					 HEADER						--/

#include DScript.nut // File & Blob Library is standalone.


##		/--		§		§File_&_Blob_Library§		§		--\
//
//	This file contains tools to interact with files (read only) and blobs.
//	Ultimately enabling the extraction of data/parameters from files. 
//
//	Both are rather similar in use one point that could be overlooked easily:
//	Files are streamed from the OS system, means changing the file, changes the output.
//	 That's used for the cIngameLogOverlay for example.
#NOTE IMPORTANT! Getting parameters over line breaks might not work. Depending on what linebreak type is used in the file.
	#					For windows (CR LF) it does add +1 additional character per line! On Unix (LF) it works correctly.
	#					see: https://en.wikipedia.org/wiki/Newline
	#					Problem the pointer skips it, adding +2 to the position.

class dfile
{
/* More interestingly is the dblob class, but as most actions which work for blobs also work for files, this is the upper class but it the end they are codependant.*/
myblob = null								// As we will work more with the derived dblob class
_buf		 = null		// chunk buffer: one readblob per 4 KB instead of one readn per byte
_bufStart	 = -1		// absolute position of _buf[0]
_skipTable	 = null		// memoized Sunday shift table
_skipPattern = null		// the pattern _skipTable was built for

	constructor(filename, path = ""){
		switch (typeof filename)
		{
			case "string":
				try {
					myblob = ::file(path+filename, "r")
					break
				} catch(notfound) {
					error("DScript ERROR!: "+filename+" not found. Necessary file for this script.")
					return
				}
			case "file" :
				myblob = filename
				break
			default :
				throw "Trying to construct with invalid parameters."
		}
	}

// |-- Special functions --|
	function getParam(param, def = "", separator = '"', offset = 0){
	/* There it is the extract a parameter function. Yay :)
		First scans until it finds the parameter, then looks for the next separator and the next behind it. Then returns the slice between these two.*/
	#NOTE IMPORTANT: dfile and dblob.getParam work differently when there are linebreaks! 
	#					dfile will give +1 character per linebreak on windows CR LF linebreaks. Unix LF is fine. #TODO didn't I fix this?
		local valid = find(param, offset)
		if (typeof valid == "integer"){										// Check if present
			if (find(separator, valid) != null){						// Search for next separator
				local fast = _readPlain(myblob.tell(), separator)
				if (fast != null)
					return fast
				local rv = ""
				while(true){
					local c = readNext(separator)
					if (c)
						rv += c.tochar()
					else
						return rv
				}
			}
		}
		#DEBUG
		// DPrint(param + " or separator " + separator + "not found.")
		return def
	}

	function getParam2(param, def = "", start = 1, length = 0, offset = 0){
		if (find(param, offset) != null){ 			// Check if present and move pointer behind pattern
			myblob.seek(param.len() - 1 + start, 'c')	// find() leaves the pointer one past the pattern's FIRST character - skip the tail, then 'start'				// move start forward
			local fast = _readPlain(myblob.tell(), '\n', length)
			if (fast != null)
				return _chompCR(fast)
			local rv = ""
			for (local i = 0; (length? i < length : true); i++){		// if length == 0 it will read to the end of the line.
				local c = readNext('\n')
				if (c)
					rv += c.tochar()
				else break						// breaks at EOS and linebreaks.
			}
			return _chompCR(rv)
		}
		#DEBUG
		// DPrint(param + " or separator " + separator + "not found.")
		return def
	}

	function getParamsWithPrefix(prefix, start = 1, keyEnd = ':'){
	/* One pass for a whole family of keys sharing a prefix, instead of one full scan per
		key. Returns {suffix: value}, where suffix is the text between the prefix and the
		next keyEnd character, and value is the rest of that line after skipping `start`
		characters. Replaces N separate getParam2 calls over the same data. */
		local found = {}
		local at    = 0
		while (true){
			local hit = find(prefix, at)
			if (hit == null || hit == false)
				break
			at = hit + prefix.len()
			myblob.seek(at, 'b')
			local key = ""
			while (true){
				local c = readNext(keyEnd)
				if (!c)
					break
				if (c == ' ' || c == '\t')		// tolerate "Env Zone 63 :" - the old fixed-offset
					continue					// read did not care about spacing either
				key += c.tochar()
			}
			myblob.seek(start, 'c')
			local val = ""
			while (true){
				local c = readNext('\n')
				if (c)
					val += c.tochar()
				else break
			}
			if (key != "")
				found[key] <- val
		}
		return found
	}

	/*
	function getParamOld(param, separator = '"', offset = 0){
	// Old slim version. Throws if not found. New ones should be faster as well, as it writes 
		return slice(
				find(separator, find(param, offset)) +1 ,
				find(separator, myblob.tell())) 	}*/


//	|-- Blob & File functions --|
	function len()
		return myblob.len()
		
	function tell()
		return myblob.tell()
	
	function seek(offset, origin = 'b')
		myblob.seek(offset, origin)
	
	function readRaw(){
	/* One byte, UNSIGNED 0..255, no escape handling. This is the reader every search
		path uses: blob[i] and readn('b') are unsigned, while readn('c') and string[i]
		are signed, and mixing the two silently breaks any pattern byte >= 0x80. */
		if (myblob.eos())
			return null
		return myblob.readn('b')
	}

	function readNext(separator = null){
		if (myblob.eos())
			return null
		local c = myblob.readn('c')
		if (c == '\\'){				// escape character
			if (myblob.eos())		// lone trailing backslash
				return null
			return myblob.readn('c')	// return the escaped character itself as a literal (it used to be skipped)
		}
		if (c == separator)
			return false
		return c
	}

	function _readPlain(from, stop, maxLen = 0)
		return null		// dfile streams a live file: no string cache, the byte loop it is

	function _chompCR(s)
		return (s.len() && s[s.len() - 1] == '\r')? s.slice(0, -1) : s	// a CRLF file's '\r' is not part of a line's value

//	|-- String like functions --|
	function slice(start, end = 0){
	/* Returns a copy containing only the elements from start to the end point.
		If start is negative it begins at the end of the stream; same for a negative end value it will take that value from the end of the stream.*/
		myblob.seek( start, start < 0? 'e' : 'b')
		if (end <= 0)
			end = myblob.len() + end			// get absolute position
		end = end - myblob.tell()				// end must be a length. So absolute position - current position
		if (end < 0){							// Still < 0? String slice would throw an error now. We slice backwards then.
			return slice(start + end, start)
		} 
		return dblob( myblob.readblob(end))
	}
	
	function CheckIfSubstring(str){
	/* Subfunction for find: Checks if the next characters in the blob match to the given substring.
		Assumes that you already have prechecked the first character.
		Both sides are compared UNSIGNED: blob bytes are 0..255, but string bytes are
		signed, so str[i] needs the & 0xFF or nothing >= 0x80 ever matches. */
		if (str.len() < 2)
			return true
		local pos = myblob.tell()
		if (pos + str.len() - 1 > myblob.len())		// pattern tail would run past EOS - no match, no out-of-range read
			return false
		local rest = myblob.readblob(str.len() - 1)	// works for files AND blobs; '[]' byte indexing does not exist on file streams
		myblob.seek(pos, 'b')						// restore the read position
		for (local i = 1; i < str.len(); i++)
		{	
			if (rest[i - 1] != (str[i] & 0xFF)){
				return false	// One char does not match
			}
		}
		return true				// All matched
	}
	
	static kChunkSize = 4096

	function _byteAt(pos){
	/* Unsigned byte at an absolute position, or null past EOS. Reads in chunks: a file
		stream costs one readblob per 4 KB here instead of one readn call per byte, and
		that constant factor matters far more in the Squirrel VM than the comparison count. */
		if (pos < 0 || pos >= myblob.len())
			return null
		if (_buf == null || pos < _bufStart || pos >= _bufStart + _buf.len()){
			myblob.seek(pos, 'b')
			local want = myblob.len() - pos
			if (want > kChunkSize)
				want = kChunkSize
			_buf      = myblob.readblob(want)
			_bufStart = pos
		}
		return _buf[pos - _bufStart]
	}

	function _dropBuffer(){
	/* dfile streams a live file - anything that could have changed underneath drops the
		buffer. Cheap insurance; the buffer is refilled on the next _byteAt. */
		_buf      = null
		_bufStart = -1
		return this
	}

	function _skipFor(pattern){
	/* Sunday bad-character table. array(256, fill) is a single native call, so building
		this costs about m operations, not 256 - which is why it pays even at 1 KB. */
		if (_skipPattern == pattern && _skipTable != null)
			return _skipTable
		local m = pattern.len()
		local t = ::array(256, m + 1)
		for (local i = 0; i < m; i++)
			t[pattern[i] & 0xFF] = m - i
		_skipTable   = t
		_skipPattern = pattern
		return t
	}

	function _findSunday(pattern, from){
	/* Sunday / Quick Search. On a mismatch it looks at the byte one PAST the window and
		shifts by that byte's entry, so shifts reach m+1. No stopString support - callers
		with a stopString stay on the plain scan. Returns an index or null. */
		local m = pattern.len()
		local n = myblob.len()
		if (m > n)
			return null
		local skip = _skipFor(pattern)
		local i    = from
		if (i < 0)
			i = 0
		while (i + m <= n){
			local j = 0
			while (j < m && _byteAt(i + j) == (pattern[j] & 0xFF))
				j++
			if (j == m){
				myblob.seek(i + 1, 'b')		// match the byte scan: pointer one past the first char
				return i
			}
			local next = _byteAt(i + m)		// the byte just past the window
			if (next == null)
				return null					// window cannot advance without running off the end
			i += skip[next]
		}
		return null
	}

	function find(pattern, start = 0, stopString = null){	// stopCharacter could be used as a hard terminator beside EOS
	/* Raw-byte search. Unlike readNext this does NOT honour '\\' escapes - a backslash is
		an ordinary byte here. Escape handling stays in getParam/getParam2, which is where
		it was ever meaningful; no skipping search can honour a byte it jumps over. */
		if (pattern == "")
			return 0							
		local n = myblob.len()
		if (start > n){						// a seek past EOS fails silently and the scan would start
			myblob.seek(0, 'e')				// wherever the pointer was - a miss, like the native path
			return null
		}
		if (start < -n)
			start = 0						// before the start: clamp, like the native path
		myblob.seek( start, (start < 0)? 'e' : 'b')	// pointer to start or end.
		if (typeof pattern == "integer"){
			local target   = pattern & 0xFF
			local stopChar = stopString? (stopString[0] & 0xFF) : -1
			while (true){
				local c = readRaw()
				if (c == null)						// EOS. NOT `if (!c)` - a literal NUL byte is falsy too.
					return null
				if (c == target)
					return myblob.tell() - 1		// Start Position is 1 before.
				if (c == stopChar && CheckIfSubstring(stopString)){
					// check if next characters match the stopString
					return false
				}
			}
		} else {
			if (pattern.len() == 1)					// If the string has only length 1 we are done.
				return find(pattern[0], myblob.tell(), stopString)
			if (stopString == null){
				_dropBuffer()						// the stream may have changed since the last search
				return _findSunday(pattern, myblob.tell())
			}
			while (true){
				local first = find(pattern[0], myblob.tell(), stopString)
				if (first == null || first == false)
					return first					// EOS (null) or stopString (false) - must stay distinct
				
				if (CheckIfSubstring(pattern))
					return first
			}
		}
	}
	
	//	|-- Metamethods --|
	/* #IMPORTANT: _typeof deliberately reports the type of the WRAPPED stream, not "instance".
		So typeof mydfile gives "file" (or "blob" for a dblob) and can NEVER be used to test
		whether something is a dfile/dblob/dCSV. Use instanceof for that - it is the only
		reliable test:	if (x instanceof ::dfile)	*/
	function _typeof()
		return typeof myblob
		
	function toblob()						// Child Labor!!!
		return (myblob.seek(0), ::dblob(myblob).toblob())	// as dblob(file) does not reset the seeker let's do it here.
	
	function todblob()
		return (myblob.seek(0), ::dblob(myblob))
	
	function _tostring()
		return ::dblob(myblob).tostring()
		
	function _get(key){
		if (typeof key == "integer") {
			myblob.seek(key)
			return myblob.readn('c')
		}
		if (key == "myfile")
			return myblob
		throw null
	}
	
	function _nexti(previdx){
		if (myblob.len() == 0){
			return null
		} else if (previdx == null) {
			return 0;
		} else if (previdx == myblob.len()-1) {
			return null;
		} else {
			return previdx + 1;
		}
	}

}


class dblob extends dfile
{
_strCache	= null		// string form of the blob, or null when not built
_strHasNul	= null		// null = not checked yet; true/false = known. NUL means no native find.
_searched	= 0			// searches so far; the string cache is only worth building from the 2nd
_cacheEntry	= null		// open() cache entry these bytes came from; dropped on the first mutation
static _openCache = {}	// full path -> {len, data, str, nul}: what open() has read so far

/* This is a custom blob like class, which works as an interface between blobs, strings and files:
	It combines basic blob&file functions like seek, writec with string operations like slice, find, +
	And advanced functions like getParam to search and extract data from a blob. */

// --------------------------------------------------------------------------

/*

 |-- Interaction with other data types
 dblob("string")			-> stores the string as blob of 8bit characters.
 dblob(blob)	 			-> stores an actual blob directly.
 dblob("A") + "string" 		-> "Astring"
 dblob("A") + blob			-> dblob('A'blob)	a real blob gets appened.
 dblob("A") + dblob("B") 	-> dblob('AB') 		combined
 dblob("A") * "string" 		-> dblob('Astring')	combined. This method is much faster!
 dblob(dblob("2"))			-> dblob('2')		no nesting.
 dblob(integer)				-> dblob(integer.tochar()) this at the moment will only write a single 8-bit character to the blob.
														only values between -128 and 127 make sense.
 
 dblob(fi|le)				-> dblob('|le')		Pointer position in file matters.
 dblob.open(fi|le, path)	-> dblob('|file')	File as a whole.
 
 |--  Get and set parts of the blob 
  dblob("ABCDE")[1] 			-> 'A'
  dblob("ABCDE")[2]  = "x"		-> dblob('AxCDE')
  dblob("ABCDE")[-2] = 'x'		-> dblob('ABCxE')
  dblob("ABCDE")[2]  = "xyz"	-> dblob('AxyzE')	this sets [3] and [4] as well.
  dblob("ABCDE")[-2] = "xyz"	-> dblob('ABCxyz')	blob will grow.

 Included functions:

 Blob like
 dblob.tell, len, writec		equal to dblob.myblob.tell, len, writen(*, 'c'); with writec expecting a string, array, blob to iterate.
 dblob.myblob or dblob.toblob() -> returns the stored blob
 
 --- String like ---
 
 dblob("A").tostring() 			-> "A"
 dblob(blob).tostring()			-> Same as above but use it to turn an actual blob into a string of characters.
 
 
 dblob.find(pattern, startposition = 0)					Both behave like the string.find and .slice functions.
 dblob.slice(begin, end = )					
 dblob.getParam(pattern, separator = '"' , offset = 0)	Looks for the pattern/parameter name and returns the part that it finds between the 
															next two occurrences of the separator.
*/


// |-- Constructor --|
	constructor(str){
		switch (typeof str)
		{
			case "string":
				myblob = ::blob(str.len())
				writec(str)
				break
			case "file" :
				// str.seek(0) let's not seek to make custom position possible.
				if (str instanceof ::dfile){
					myblob = str.myblob.readblob(str.len())
				}
				else {
					myblob = str.readblob(str.len())
				}
				(str instanceof ::dfile? str.myblob : str).close()
				break
			case "blob" :
					if (str instanceof dblob)
						myblob = str.myblob
					else
						myblob = str
				break
			case "float" :
				str.tointeger()
			case "integer" :
				myblob = ::blob()
				myblob.writen(str, 'c') // 'c' 8 bit signed integer (char)
				break
			default :
				throw "Trying to construct a dblob with invalid parameter."
		}
	}

	function open(filename, path = ""){
	/* Caches each file's bytes, and later its string form, by full path, so the '>' operator
		stops re-reading and re-scanning the file on every evaluation. Each call still gets its
		own dblob over a COPY of the bytes, so a caller mutating it cannot poison the cache.
		shortcut: an edit that keeps the file's length is not seen until script_reload;
		compare content instead if that ever bites. */
		local name = path + filename
		local f    = null
		try
			f = ::file(name, "r")
		catch(notfound){
			error(filename+" not found. Necessary file for this script.")//, kDoPrint, ePrintTo.kMonolog | ePrintTo.kLog | ePrintTo.kUI)
			return null
		}
		local n     = f.len()
		if (n == 0){					// readblob(0) throws "no data left to read"
			if (name in _openCache)
				delete _openCache[name]		// else a same-length refill would be served stale
			f.close()
			return dblob("")
		}
		local entry = (name in _openCache)? _openCache[name] : null
		local reuse = entry != null && entry.len == n
		if (!reuse){
			local data = null
			try
				data = f.readblob(n)
			catch (e){
				f.close()
				error(filename + " could not be read: " + e)
				return null
			}
			entry = {len = n, data = data, str = null, nul = null}
			_openCache[name] <- entry
		}
		f.close()
		entry.data.seek(0, 'b')
		local d = dblob(entry.data.readblob(n))
		d._cacheEntry = entry
		d._strCache   = entry.str
		d._strHasNul  = entry.nul
		if (reuse)
			d._searched = 1		// a file read again is a file searched again: go native at once
		return d
	}

//	|-- Blob like function --|
	function writec(str){
		foreach (char in str)
				myblob.writen(char,'c')
		_invalidate()
	}
	
//	|-- Metamethods -- |
	function toblob()
		return myblob
	
	function _invalidate(){
	/* Every mutator must call this. A stale cache is a wrong search result.
		NOTE: dblob(anotherDblob) shares the underlying blob, so mutating one does not
		invalidate the other's cache. That aliasing predates this cache; avoid it. */
		_strCache  = null
		_strHasNul = null
		_cacheEntry = null
		return this
	}

	function _asString(){
	/* Cached string form, for the native string.find fast path. Also records whether the
		data contains a NUL - Squirrel's string.find is strstr-based and stops there, so
		NUL-bearing blobs have to keep using the byte scan.
		Deliberately RAW: no escape handling, because find() is raw-byte. _tostring is
		the escape-aware one and reuses this cache only when the data holds no backslash. */
		if (_strCache != null)
			return _strCache
		if (_cacheEntry != null){				// open()ed bytes: the SHARED string comes from the pristine
			if (_cacheEntry.nul == null){		// copy, never from this instance's bytes - a raw write that
				local pristine = ::dblob(_cacheEntry.data)	// skipped _invalidate would poison every later open()
				_cacheEntry.str = pristine._asString()
				_cacheEntry.nul = pristine._strHasNul
			}
			_strHasNul = _cacheEntry.nul
			_strCache  = _cacheEntry.str
			return _strCache
		}
		local n = myblob.len()
		if (_strHasNul == null){				// decide once, remember until the next mutation
			_strHasNul = false
			for (local i = 0; i < n; i++){
				if (myblob[i] == 0){
					_strHasNul = true
					break
				}
			}
		}
		if (_strHasNul)							// no point building a string native find cannot use
			return null
		_strCache = _joinBytes(0, n)
		return _strCache
	}

	static kByteChar = []		// kByteChar[b] == b.tochar(), filled on first use
	function _joinBytes(lo, hi){
	/* Balanced binary concatenation over a half-open byte range. Squirrel strings are
		immutable, so the obvious `str += c.tochar()` loop is O(n^2); merging halves is
		O(n log n). Squirrel has no join(), or this would be one call. */
		if (hi <= lo)
			return ""
		if (kByteChar.len() == 0)
			for (local i = 0; i < 256; i++)
				kByteChar.append(i.tochar())
		local parts = []
		for (local i = lo; i < hi; i += 16){		// 16-byte leaves: an array read beats a tochar() call
			local e = (i + 16 < hi)? i + 16 : hi
			local s = ""
			for (local j = i; j < e; j++)
				s += kByteChar[myblob[j]]
			parts.append(s)
		}
		local m = parts.len()
		while (m > 1){						// merge neighbours pairwise until one is left
			local h = 0
			local i = 0
			for (; i + 1 < m; i += 2)
				parts[h++] = parts[i] + parts[i + 1]
			if (i < m)
				parts[h++] = parts[i]
			m = h
		}
		return parts[0]
	}

	function _readPlain(from, stop, maxLen = 0){
	/* Native shortcut for the getParam/getParam2 value reads: the bytes from `from` up to the
		next `stop` byte or EOS, at most maxLen of them when maxLen > 0, leaving the pointer
		where the byte loop would. Only on a warm blob, and only when the range holds no '\\'.
		Returns null whenever the byte loop has to do it. */
		if (_strCache == null || typeof stop != "integer" || stop <= 0 || stop > 127 || maxLen < 0)
			return null
		local s = _strCache
		local n = s.len()
		if (from < 0 || from > n)
			return null
		local end  = s.find(stop.tochar(), from)
		local next = (end == null)? n : end + 1		// the loop consumes the stop byte
		if (end == null)
			end = n
		if (maxLen > 0 && from + maxLen <= end){		// the length runs out first
			end  = from + maxLen
			next = end
		}
		local v = s.slice(from, end)
		if (v.find("\\") != null)
			return null							// escapes: only the byte loop gets those right
		myblob.seek(next, 'b')
		return v
	}

	function _tostring(){
	/* Escape handling means the output is not a straight byte range, so scan for a
		backslash first: when there is none - the overwhelmingly common case - hand the
		whole blob to the balanced join. Only fall back to the per-byte loop otherwise. */
		if (_strCache != null && _strCache.find("\\") == null)
			return _strCache		// warm blob, nothing to unescape: the raw form is the output
		local n = myblob.len()
		local hasEscape = false
		for (local i = 0; i < n; i++){
			if (myblob[i] == '\\'){
				hasEscape = true
				break
			}
		}
		if (!hasEscape)
			return _joinBytes(0, n)
		local str = ""
		for (local i = 0; i < n; i++){
			local c = myblob[i]
			if (c == '\\'){							// escape Char, skip it and add next.
				if (i + 1 >= n)						// lone trailing backslash - used to read past the end
					break
				c = myblob[i+1]
				i += 1
			}
			str += c.tochar()
		}
		return str
	}		
		
	function _add(other){
		myblob.seek(0,'e')
		if (typeof other == "string")				// documented: dblob("A") + "string"
			writec(other)
		else
			myblob.writeblob(other instanceof ::blob? other : other.myblob)	// distinguish between blob and dblob.
		_invalidate()
		return this
	}	
	
	function _mul(other){
		myblob.seek(0,'e')
		writec(other)			// writec already invalidates
		return this
	}
	
	function _set(key, value){
		if (typeof key == "integer"){
			if (typeof value == "integer")
				myblob[key] = value
			else {
				myblob.seek(key, key < 0? 'e' : 'b')
				writec(value)
			}
			_invalidate()
		}
	}
	
	function find(pattern, start = 0, stopString = null){
	/* Native string.find is C and beats any interpreted scan at these sizes. It is only
		usable when: the pattern is a string, the data holds no NUL (strstr stops there),
		and no stopString is in play (native find cannot honour a terminator). Everything
		else falls through to the byte scan inherited from dfile. */
		if (typeof pattern == "integer" && stopString == null && _strCache != null && (pattern & 0xFF) != 0)
			pattern = (pattern & 0xFF).tochar()		// a warm blob answers single bytes natively too
		if (typeof pattern != "string" || pattern == "" || stopString != null)
			return base.find(pattern, start, stopString)

		// A NUL in the pattern, checked BEFORE building anything. Do NOT use
		// pattern.find((0).tochar()) here: string.find is strstr-based, a one-NUL string
		// is the empty string to strstr, and it therefore matches at 0 every time - which
		// silently sent every single search down the fallback path.
		for (local i = 0; i < pattern.len(); i++){
			if ((pattern[i] & 0xFF) == 0)
				return base.find(pattern, start, stopString)
		}

		// Building the cache costs a full pass over the blob, which is more than a single
		// byte scan usually needs. So the first search on a blob stays on the byte scan and
		// only a repeat search pays for the cache - after which it is ~400x cheaper.
		if (_searched < 1 && _strCache == null){
			_searched++
			return base.find(pattern, start, stopString)
		}

		local s = _asString()
		if (s == null)								// data holds a NUL - native find would truncate
			return base.find(pattern, start, stopString)

		local from = start
		if (from < 0)								// native find ignores a negative start
			from = s.len() + from
		if (from < 0)
			from = 0
		if (from > s.len())
			myblob.seek(0, 'e')				// a miss leaves the pointer at EOS, like the byte scan
		if (from > s.len())
			return null

		local at = s.find(pattern, from)
		if (at == null)
			myblob.seek(0, 'e')
		if (at == null)
			return null
		myblob.seek(at + 1, 'b')					// match the byte scan: pointer one past the first char
		return at
	}

	function _get(key){
		if (typeof key == "integer") {
			return myblob[key]
		}
		throw null
	}
	
}

class dCSV extends dblob
{
	useRowKey 	= null	// will turn this into a table then
	useFile	  	= null
	lines		= null
	static default_args = {path = "", useRowKey = true, stream = false,separator = '\t', delimiter = '\'', commentstring = "//", streamFile = false}

// |-- Constructor --|	
	constructor(str, useFirstColumnAsKey = true, separator = '\t', delimiter = '\'', commentstring = "//", streamFile = false){
		if (streamFile && typeof str == "file"){
			if (str instanceof ::dfile)
				myblob = str.myblob
			else
				myblob = str
		}
		else if (typeof str == "string"){
			try
				base.constructor(::file(str, "r"))
			catch (notfound)
				throw "DScript (dCSV) ERROR!: "+str+" not found. Necessary file for this script."
		}
		else
			base.constructor(str)				// file or blob
		
		useRowKey	  = useFirstColumnAsKey
		useFile 	  = streamFile
		lines 		  = []	
		createCSVMatrix(separator, commentstring, delimiter)
	}
	
	// open uses optional inputs via a list!
	function open(filename, args = null){
		if (!args)
			args = default_args
		else {
			if (typeof args != "table")
				throw "DScript ERROR: For dCSV.open(filename, path = \"\", args = null). args must be provides as a {parameter = value} table."
			args.setdelegate(default_args)	// look up defaults if not present.
		}
		return dCSV(::file(args.path + filename, "r"), args.useRowKey, args.separator, args.delimiter, args.commentstring, args.streamFile)
	}

// |-- Extract Data --|
	function _get(key){						// metamethod, dCSV[0] or dCSV[myRow] => dCSV[line][#column]
		if (typeof key == "integer") {
			return lines[key]
		}
		if (useRowKey && key in useRowKey)
			return useRowKey[key]
		// Alternative CSV like notation: dCSV[A1], #NOTE here that A is column, and 1 is row
		if (key.len() > 1 && key[0] < 91 && key[1] < 58)
			return lines[key.slice(1).tointeger() - 1][key[0] - 65]	// 65 is the ASCII difference between A and 0
		throw null
	}
	
	function _call(instance, line, column = null){
		line = this[line]							// via _get
		if (!column)
			return line
		if (typeof column == "integer")
			return line[column]
		local idx = lines[0].find(column)			// try to find header
		if (idx >= 0)
			return line[idx]			
		throw "CSV [" + line[0] + " / " + column + "] does not exist."
	}

// |-- Output --|
// remember print() uses tostring() and will print the raw context of the file/blob	
	function dump(unformatted = false){
	/* unformatted = true will dump two tables for tables that have been created with useRosKey*/
		print("Amount of CSV lines:" + lines.len())
		if (useRowKey){
			print("Lookup table with valid keys:\n\tKey\t:\tValues")
			foreach (key, val in useRowKey){
			local line = ""
				foreach (entry in val)
					line += "\t"+entry
				print(key + "\t:" + line)
			}
			print("==============\n")
		} else unformatted = true
		if(unformatted){
			print("Stored Raw Data:")
			foreach (key, val in lines){
				local line = ""
				foreach (entry in val)
					line += "\t"+entry
				::Debug.MPrint(key + ":" + line)
			}
		}
	}
	
	function GetMatrix(){
		return lines
	}

// |-- Input Interpretation --|
	function createCSVMatrix(separator = '\t', commentstring = "//", delimiter = '\''){
		myblob.seek(0,'b')		// Make sure pointer is at start
		do {									// This loop is a line
			local c = myblob[tell()]
			if (c == '\n' || c == '\r'){
				myblob.seek(1,'c')
				continue
			}
			local curline 		  	= []
			local delimiteractive 	= null
			local lineraw 			= ""
			while(true){				// This loops a cell
				if (myblob.eos()){					// e.g. the file ends with a separator - nothing more to read
					if (lineraw != "")
						curline.append(lineraw)
					break
				}
				local c = myblob.readn('c')
				if (c == delimiter){
					// check if next character is delimiter again, if it is it will be added if not sets delimiter = false and continue with next char.
					if (delimiteractive){
						c = myblob.readn('c')
						if (c != delimiter)
							delimiteractive = false
					} else if (delimiteractive == null){	// Turn on the delimiter
							delimiteractive = true
							c = myblob.readn('c')
					}
				} else if (delimiteractive == null)		// Disable Delimiter for this cell
							delimiteractive = false
				// comment fix from these alternative " used in spreadsheets.
				if (!delimiteractive){
					if (c == separator){
						// if active treat as char but if not seperate here.
						#DEBUG POINT
						// print(lineraw)
						if (lineraw != "")
							curline.append(lineraw)
						lineraw = ""
						delimiteractive = null
						continue
					}
					if (c == '\n'){ 	// A newline can be added if within a delimiter
						if (lineraw != "")
							curline.append(lineraw)
						lineraw = ""
						break
					}
				}
				if (c == commentstring[0]){
					if (CheckIfSubstring(commentstring)){
						if (lineraw != "")
							curline.append(lineraw)
						find('\n',tell())	// move pointer to end of line.	
						break
					}
				}
				switch (c){
				// this fixes the string like „“ to be a "
					case 108 - 255:
					case 109 - 255:
					case 124 - 255:
						c = '"'
				}
				lineraw += c.tochar()
				// lineraw = ::split(lineraw, separator)
				if (myblob.eos() && lineraw != ""){
					curline.append(lineraw)
					break
				}
			}
			if (curline.len())
				lines.append(curline)
			
		} while(!myblob.eos())
		
		if 	(useRowKey){
			useRowKey = {}
			foreach (line in lines){
				if (line.len() && line[0] != "")
					useRowKey[line[0]] <- line					// Line is added as reference, so memory wise this be not so expensive.
			}													// Not because of that the key is still present in the line.
		}
	}
	
	function refresh(separator = '\t',delimiter = '\'', commentstring = "//"){
		if (typeof myblob != "file")
			throw "dCSV not initialized as stream. Can't refresh."
		lines = []		// createCSVMatrix appends - without this every refresh duplicated all rows
		createCSVMatrix(separator, commentstring, delimiter)
	}

}

//::dCSV.open("Untitled 1.csv",{path = "./usermods/"}).dump(true)

################################################################
##################    Game related scripts    ##################
################################################################

## Persistent Saves
/* There are two different scripts, which both have their advantages and disadvantages:

DPersistentSaveSimple:
Advantage: No conflicts with other authors.
Disadvantage: 1 file per event

DPersistentSave:
Advantage: Can cause conflict
Disadvantage: Multiple event's in one file

*/


class DPersistentSaveSimple extends DRelayTrap
{
DefOff = null
	
	function OnBeginScript(){
		// At Mission start create timestamp.
		if (DGetParam(_script + "ClearAtNewGame", true) && !Quest.Exists("DTimestamp")){
			Quest.Set("DTimestamp", (date().yday<<11)+(date().hour<<6)+(date().min))
		}
		
		// At SaveGame load, sent message?
		local IsOn = null
		if (DGetParam(_script + "ClearAtNewGame", true)){
			IsOn = ::format("%s_%X.dsav", DGetParam(_script + "EventName"), Quest.Get("DTimestamp"))
		} else {
			IsOn = DGetParam(_script + "EventName") + ".dsav"
		}
		
		IsOn = Engine.FindFileInPath("install_path", IsOn, string())

		if (IsOn)
			base.DRelayMessages("On")
		
		if (RepeatForCopies(callee()))
			base.OnBeginScript()
	}
	
	function DoOn(DN){
		local event_name = DGetParam(_script + "EventName")
		if (DGetParam(_script + "ClearAtNewGame", true)){
			event_name = ::format("%s_%X", event_name, Quest.Get("DTimestamp"))
		}
		// make a save
		Debug.Command("dump_cmds", event_name + ".dsav")
	}

}

class cDCustomHandler
{
	/* Handler archetype which is not a SqRootScript */
	constructor(){
		ScriptHandlerHandshake()
		::getroottable()[GetClassName()] <- this		// can't be inited twice. Not it is the instance.
	}
	
	function GetClassName(){
		if (!("ClassName" in this)) 
			error("Please add a ClassName slot to your CustomHandler class")
		return ClassName
	}
	
	function ScriptHandlerHandshake(){
	/* Checks if other one has been constructed, if the Register will be done by the ::DHandler.
		After Registration DoAfterRegistration is called.*/
		if (::DHandler){
			::DHandler.RegisterExternHandler(GetClassName(), this)
		}
	}
	
}

class cDSaveHandler extends cDCustomHandler
{
	ClassName 	= "DSaveHandler"
	File		= null
	rawdata		= null
	MPrint  	= null
	Saves		= null
	MissData	= null
		
	constructor(){
		base.constructor()
		if (!Quest.Exists("DTimestamp")){
			Quest.Set("DTimestamp", (date().yday<<11)+(date().hour<<6)+(date().min))
		}
	}
	
	function DoAfterRegistration(){
	/* At this point DScriptHandler and DSaveHandler are initiated.*/
		
		// Register FingerPrint; value is get from DHandler
		RegisterPrint(::DHandler.DGetParamRaw("DMissionFingerPrint", "[auto]"))
	
	}
	
	function RegisterPrint(finger){
	/* Author can register a custom print or use a automatic one. */
	
		if (typeof finger != "string" || finger.len() > 9)
			throw "DMissionFingerPrint must be a string of length 9 or fewer."
			
		if (finger.tolower() == "[auto]")
			GetMissionPrint()
		else
			MPrint  = "$" + finger
		
		// Init data
		Saves = {}
		GetSaveRaw()	// MissData now set
		if (::DHandler.DGetParamRaw("DMissionDebug") && !::DHandler.DGetParamRaw("DMissionFingerPrint", null))
			print("DScript: DPersistentSave [auto]Mission FingerPrint is:" + MPrint)
	}
	
	function GetMissionPrint(){
		if (MPrint)
			return MPrint		
		
		// Make [auto]matic print.
		local name = string()
		local map  = string()
		Version.GetCurrentFM(name)
		Version.GetMap(map)
	
		name = name.tostring()
		map  = map.tostring()

		local stamp = ""
		// first 4 name characters
		if (name != "" && !IsEditor()){
			if (::startswith(name.tolower(),"the") && name.len() > 7)	// to make this more unique, filter out missions starting with the.
				stamp = name.slice(4,7)
			else
				stamp = name.slice(0,3)
		} else {
			if (!IsEditor())
				print("DScript Warning: DPersistentSave: FM Name not set - hopefully still playtest.", kDoPrint, ePrintTo.kLog | ePrintTo.kUI)
		}
		// Last 3 character of miss file
		if (map.len() >= 6)
			stamp += map.slice(-6,-4)	// last 4 are '.mis'
		// And some check characters via both names
		local key = 0
		for (local i = 1; i < name.len(); i++)	// probably 0 in editor.
			key += name[i]
		MPrint = "$" + stamp + (key % 126 + 33).tochar()
		for (local i = 1; i <  map.len(); i++)
			key += map[i]
		MPrint += (key % 63 + 33).tochar()
		
		// 4 name characters, 3 mis characters, 2 checksums + $ = 10 characters for the stamp.
		// 53 characters / bytes left for data
		return MPrint
	}
	
	function GetSaveRaw(){
		if (!Engine.FindFileInPath("install_path", eDLoad.kFile, string())){
			Debug.Command("dump_tagblocks_vals") 					// file not present create it.
		}
		
		File 	= ::dfile(eDLoad.kFile)
		local _start = File.find(eDLoad.kStart)
		local _end   = File.find(eDLoad.kEnd)
		if (_start == null || _end == null){
			print("DScript ERROR: DPersistentSave: data markers not found in " + eDLoad.kFile)
			rawdata = ::dblob("")
		} else
			rawdata = File.slice(_start, _end)	// blobs are way faster than doing this in the stream. More memory though.
		local slot = null
		local envzones = rawdata.getParamsWithPrefix("Env Zone ", 2)	// one pass instead of eight scans
		for (local i = 63; i > 55; i--){							// While possible to check all slots. Limiting it to 8 slots.
			local zkey  = i.tostring()
			local param = (zkey in envzones)? envzones[zkey] : null
			// print("P" + i + "=" + param + "'")
			if (param == null || param == ""){										// Store first found empty slot.
				if (!slot){
					slot = i
				}
			} else if (param[0] == '$'){							// Save data from other missions.
				if (::startswith(param, GetMissionPrint())){		// Save for this mission found
					slot 	 = i
					MissData = param
				}
				Saves[i] <- param
			}
		}
		if (slot || Saves.len() <= 8){								// Check if all are really saves.
			if (!slot){
			// All slots were used by EnvMaps or other missions.
				// Check if a slot is not used by a save.
				if (::DHandler.DGetParamRaw("DMissionDebug"))
					print("DScript: DPersistentSave: Found no slot, but saves avaliable")
				for (local i = 63; i > 55; i--){
					if (!(i in Saves)){
						slot = i
					}
				}
			}
			// For the current mission the slot shall always be 63
			if (slot != 63){
				if (::DHandler.DGetParamRaw("DMissionDebug"))
					print("DScript: DPersistentSave: mission save not in 63, moving others down by 1.")
				local temp = {} 									// Deleting and shifting during a foreach, bad idea use a new table.
				foreach (idx, save in Saves){
					// lower number by 1
					if (idx == slot)	// Else stored twice.
						continue	
					temp[idx.tointeger() - 1] <- Saves[idx]			// Oldest in Slot 56 now not valid anymore.
				}
				Saves 		= temp
			}
		} else {
			// No empty slot and all used by saves wow. Remove older saves.
			local temp = {}
			for (local i = 56; i < 64; i++){
				temp[i - 1] <- Saves[i]
			}
			Saves = temp
		}
		if (!MissData)
			MissData = GetMissionPrint()
			for (local i = MissData.len(); i < 63; i++)	// pad to the fixed record length: 10 print + 53 data characters
				MissData += "-"
		Saves[63] <- MissData
		return MissData
	}
	
	function SaveFile(){
		// Create a backup for used envmaps, or other saves
		local backup ={}
		Debug.Command("dump_tagblocks_vals", "DumpForBackups")
		rawdata = File.slice(File.find(eDLoad.kStart), File.find(eDLoad.kEnd))
		local envzones = rawdata.getParamsWithPrefix("Env Zone ", 2)	// one pass instead of one scan per slot
		foreach (slot, save in Saves){
			local zkey = slot.tostring()
			local data = (zkey in envzones)? envzones[zkey] : ""			// original mission data
			if (data != "")
				backup[slot] <- data
			Engine.SetEnvMapZone(slot, Saves[slot]);
		}
		Debug.Command("dump_tagblocks_vals", "NowSave")								// persistent save data
		foreach (slot, save in backup){												// restore backup
			Engine.SetEnvMapZone(slot, save);
		}
	}
	
	function SetEvent(event_id, value, instantly = true){
		assert(value >= 0 && value < 16)
		MissData = MissData.slice(0, -event_id) + ::format("%X", value) + (event_id > 1? MissData.slice(-event_id + 1) : "")
		// TODO also do a backup blob
		if (instantly)
			SaveFile()
	}
	
	function HexCharToInt(c){
	/* Squirrel seams to have no function to turn a string like "0xF" into a number.
		This very very dirty while 0-F are 0-15 it will continue with G = 16,... a = 42*/
		if (c <= '9')
			c -= '0'
		else
			c -= 55 // 'A' + 10
		return c
	}
	
	function GetEvent(event_id){
		if (MissData[MissData.len() - event_id] != '-')
			return ::DScript.CompileExpressions("0x",MissData[MissData.len() - event_id].tochar()) // HEX to int. # TODO is there really no easy way for hexstring to int???
		return null
	}


}


class DPersistentSave extends DRelayTrap
{
DefOff  = null
EventID	= null
	constructor(){
		if (IsEditor() == 1)
			OnBeginScript()
		base.constructor()
	}

	function OnBeginScript(){
		// Create Handler if not present
		if (!("DSaveHandler" in getroottable()) || !::DSaveHandler)	// not set or null
			::cDSaveHandler()
		if (IsEditor() != 1)
			base.OnBeginScript()
	}
	
	function OnSim(){
		// Doing this on Sim to be sure that all necessary Data has been set during BeginScript
		if (!message().starting)
			return
		
		// Get EventID
		EventID = DGetParam(_script + "EventID", null)
		if (!EventID || EventID > 57){
			DPrint("ERROR: EventID not set. Values between 1 to 57", kDoPrint, ePrintTo.kMonolog | ePrintTo.kUI)
			return
		}
		// Get EventValue
		local event_data = DSaveHandler.GetEvent(EventID)
		DPrint("Event Data is "+ event_data)
		// Is data not null 0 -> 15
		if (event_data >= 0){
			// DataMatch does allow some advanced comparison.
			local test = DGetParam(_script + "DataMatch", null)				// gives a test string like "%d == 4"
			if (test){
				if (::DScript.CompileExpressions(::format(test, event_data)))	// Does the test return true?
					base.DRelayMessages("On", userparams(), _script, event_data)
			} else {
			// Just differentiate between TRUE > 0 and FALSE == 0
				base.DRelayMessages(event_data? "On" : "Off", userparams(), _script, event_data)
			}
		}
		
		// Repeat
		if (RepeatForCopies(::callee()))
			base.OnMessage()
	}
	
	function DoOn(DN){
		local EventID = DGetParam(_script + "EventID")
		if (DGetParam(_script + "AllowNewGame")){
			// (leftover from DPersistentSaveSimple removed: event_name does not exist here and SetEvent takes no name)
		}
		::DSaveHandler.SetEvent(EventID, DGetParam(_script + "Data", 1))
	}

}
