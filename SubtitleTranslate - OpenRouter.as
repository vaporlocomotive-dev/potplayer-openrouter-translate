/*
	Real-time subtitle translation for PotPlayer using OpenRouter.
*/

// void OnInitialize()
// void OnFinalize()
// string GetTitle() 													-> get title for UI
// string GetVersion() 													-> get version for manage
// string GetDesc() 														-> get detail information
// string GetLoginTitle() 												-> get title for login dialog
// string GetLoginDesc() 												-> get desc for login dialog
// string GetUserText() 												-> get user text for login dialog
// string GetPasswordText() 											-> get password text for login dialog
// string ServerLogin(string User, string Pass) 							-> login
// void ServerLogout() 													-> logout
//------------------------------------------------------------------------------------------------
// array<string> GetSrcLangs() 											-> get source language
// array<string> GetDstLangs() 											-> get target language
// string Translate(string Text, string &in SrcLang, string &in DstLang) 	-> do translate

array<string> LangTable =
{
	"",
	"Albanian",
	"Arabic",
	"Armenian",
	"Awadhi",
	"Azerbaijani",
	"Bashkir",
	"Basque",
	"Belarusian",
	"Bengali",
	"Bhojpuri",
	"Bosnian",
	"Brazilian Portuguese",
	"Bulgarian",
	"Cantonese",
	"Catalan",
	"Chhattisgarhi",
	"Chinese",
	"Croatian",
	"Czech",
	"Danish",
	"Dogri",
	"Dutch",
	"English",
	"Estonian",
	"Faroese",
	"Finnish",
	"French",
	"Galician",
	"Georgian",
	"German",
	"Greek",
	"Gujarati",
	"Haryanvi",
	"Hebrew",
	"Hindi",
	"Hungarian",
	"Indonesian",
	"Irish",
	"Italian",
	"Japanese",
	"Javanese",
	"Kannada",
	"Kashmiri",
	"Kazakh",
	"Konkani",
	"Korean",
	"Kyrgyz",
	"Latvian",
	"Lithuanian",
	"Macedonian",
	"Maithili",
	"Malay",
	"Maltese",
	"Mandarin",
	"Mandarin Chinese",
	"Marathi",
	"Marwari",
	"Min Nan",
	"Moldovan",
	"Mongolian",
	"Montenegrin",
	"Nepali",
	"Norwegian",
	"Oriya",
	"Pashto",
	"Persian",
	"Polish",
	"Portuguese",
	"Punjabi",
	"Rajasthani",
	"Romanian",
	"Russian",
	"Sanskrit",
	"Santali",
	"Serbian",
	"Sindhi",
	"Sinhala",
	"Slovak",
	"Slovene",
	"Slovenian",
	"Spanish",
	"Swedish",
	"Turkish",
	"Ukrainian",
	"Urdu",
	"Uzbek",
	"Vietnamese",
	"Welsh"
};

string UserAgent = "PotPlayer-OpenRouter-Translate/1.0";

// User-editable defaults. Leave DefaultModel empty to use the OpenRouter
// account's configured default model. Never put an API key in this file.
string OpenRouterEndpoint = "https://openrouter.ai/api/v1/chat/completions";
bool AllowCustomEndpointHost = false;
string DefaultModel = "";
string AppReferer = "";
string AppTitle = "";
string RequestTemperature = "0.2";
string RequestMaxCompletionTokens = "1024";
string RequestTopP = "0.9";
string RequestFrequencyPenalty = "0";
string RequestPresencePenalty = "0";
bool DenyProviderDataCollection = false;
bool RequireZeroDataRetention = false;
bool EnableRequestTimeout = true;
int RequestTimeoutMs = 30000;
bool DebugMode = false;
bool ProtectSubtitleMarkup = true;
bool EnableQualityRetry = true;
int MaxQualityRetries = 1;
bool EnableSubtitleCache = true;
int MaxCacheItems = 256;

array<string> ProtectionTokens =
{
	"__POT_TAG_A__",
	"__POT_TAG_B__",
	"__POT_TAG_C__",
	"__POT_TAG_D__",
	"__POT_TAG_E__",
	"__POT_TAG_F__",
	"__POT_TAG_G__",
	"__POT_TAG_H__",
	"__POT_TAG_I__",
	"__POT_TAG_J__",
	"__POT_TAG_K__",
	"__POT_TAG_L__",
	"__POT_TAG_M__",
	"__POT_TAG_N__",
	"__POT_TAG_O__",
	"__POT_TAG_P__",
	"__POT_TAG_Q__",
	"__POT_TAG_R__",
	"__POT_TAG_S__",
	"__POT_TAG_T__",
	"__POT_TAG_U__",
	"__POT_TAG_V__",
	"__POT_TAG_W__",
	"__POT_TAG_X__",
	"__POT_TAG_Y__",
	"__POT_TAG_Z__",
	"__POT_TAG_AA__",
	"__POT_TAG_AB__",
	"__POT_TAG_AC__",
	"__POT_TAG_AD__",
	"__POT_TAG_AE__",
	"__POT_TAG_AF__",
	"__POT_TAG_AG__",
	"__POT_TAG_AH__",
	"__POT_TAG_AI__",
	"__POT_TAG_AJ__",
	"__POT_TAG_AK__",
	"__POT_TAG_AL__",
	"__POT_TAG_AM__",
	"__POT_TAG_AN__",
	"__POT_TAG_AO__",
	"__POT_TAG_AP__",
	"__POT_TAG_AQ__",
	"__POT_TAG_AR__",
	"__POT_TAG_AS__",
	"__POT_TAG_AT__",
	"__POT_TAG_AU__",
	"__POT_TAG_AV__",
	"__POT_TAG_AW__",
	"__POT_TAG_AX__",
	"__POT_TAG_AY__",
	"__POT_TAG_AZ__",
	"__POT_TAG_BA__",
	"__POT_TAG_BB__",
	"__POT_TAG_BC__",
	"__POT_TAG_BD__",
	"__POT_TAG_BE__",
	"__POT_TAG_BF__",
	"__POT_TAG_BG__",
	"__POT_TAG_BH__",
	"__POT_TAG_BI__",
	"__POT_TAG_BJ__",
	"__POT_TAG_BK__",
	"__POT_TAG_BL__",
	"__POT_TAG_BM__",
	"__POT_TAG_BN__",
	"__POT_TAG_BO__",
	"__POT_TAG_BP__",
	"__POT_TAG_BQ__",
	"__POT_TAG_BR__",
	"__POT_TAG_BS__",
	"__POT_TAG_BT__",
	"__POT_TAG_BU__",
	"__POT_TAG_BV__",
	"__POT_TAG_BW__",
	"__POT_TAG_BX__",
	"__POT_TAG_BY__",
	"__POT_TAG_BZ__",
	"__POT_TAG_CA__",
	"__POT_TAG_CB__",
	"__POT_TAG_CC__",
	"__POT_TAG_CD__",
	"__POT_TAG_CE__",
	"__POT_TAG_CF__",
	"__POT_TAG_CG__",
	"__POT_TAG_CH__",
	"__POT_TAG_CI__",
	"__POT_TAG_CJ__",
	"__POT_TAG_CK__",
	"__POT_TAG_CL__",
	"__POT_TAG_CM__",
	"__POT_TAG_CN__",
	"__POT_TAG_CO__",
	"__POT_TAG_CP__",
	"__POT_TAG_CQ__",
	"__POT_TAG_CR__",
	"__POT_TAG_CS__",
	"__POT_TAG_CT__",
	"__POT_TAG_CU__",
	"__POT_TAG_CV__",
	"__POT_TAG_CW__",
	"__POT_TAG_CX__",
	"__POT_TAG_CY__",
	"__POT_TAG_CZ__",
	"__POT_TAG_DA__",
	"__POT_TAG_DB__",
	"__POT_TAG_DC__",
	"__POT_TAG_DD__",
	"__POT_TAG_DE__",
	"__POT_TAG_DF__",
	"__POT_TAG_DG__",
	"__POT_TAG_DH__",
	"__POT_TAG_DI__",
	"__POT_TAG_DJ__",
	"__POT_TAG_DK__",
	"__POT_TAG_DL__",
	"__POT_TAG_DM__",
	"__POT_TAG_DN__",
	"__POT_TAG_DO__",
	"__POT_TAG_DP__",
	"__POT_TAG_DQ__",
	"__POT_TAG_DR__",
	"__POT_TAG_DS__",
	"__POT_TAG_DT__",
	"__POT_TAG_DU__",
	"__POT_TAG_DV__",
	"__POT_TAG_DW__",
	"__POT_TAG_DX__"
};

string GetTitle()
{
	return "{$CP949=OpenRouter 번역$}{$CP950=OpenRouter 翻譯$}{$CP0=OpenRouter translate$}";
}

string GetVersion()
{
	return "1";
}

string GetDesc()
{
	return "https://openrouter.ai/";
}

string GetLoginTitle()
{
	return "OpenRouter settings";
}

string GetLoginDesc()
{
	return "Input an OpenRouter model ID (optional) and API key. A blank model uses your account default.";
}

string GetUserText()
{
	return "model (optional):";
}

string GetPasswordText()
{
	return "API key:";
}

string runtime_model;
string api_key;
string last_error;
array<string> CacheKeys;
array<string> CacheValues;

void ClearCache()
{
	while (CacheKeys.size() > 0) CacheKeys.removeAt(0);
	while (CacheValues.size() > 0) CacheValues.removeAt(0);
}

string ToAsciiLower(string text)
{
	string upper = "ABCDEFGHIJKLMNOPQRSTUVWXYZ";
	string lower = "abcdefghijklmnopqrstuvwxyz";
	string ret = "";
	for (int i = 0, len = text.length(); i < len; i++)
	{
		string ch = text.substr(i, 1);
		int idx = upper.find(ch);
		ret += (idx >= 0) ? lower.substr(idx, 1) : ch;
	}
	return ret;
}

bool IsAsciiVisible(string ch)
{
	if (ch.length() != 1) return false;
	string visible = "!\"#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~";
	return visible.find(ch) >= 0;
}

bool IsAsciiPrintable(string ch)
{
	return ch == " " || IsAsciiVisible(ch);
}

bool IsAllAsciiVisible(string text)
{
	for (int i = 0, len = text.length(); i < len; i++)
	{
		if (!IsAsciiVisible(text.substr(i, 1))) return false;
	}
	return true;
}

bool IsAllAsciiPrintable(string text)
{
	for (int i = 0, len = text.length(); i < len; i++)
	{
		if (!IsAsciiPrintable(text.substr(i, 1))) return false;
	}
	return true;
}

bool IsControlChar(string ch)
{
	if (ch.length() != 1) return false;
	string nul = "\x00";
	if (nul.length() == 1 && ch == nul) return true;
	string controls = "\x01\x02\x03\x04\x05\x06\x07\x08\t\n\x0B\x0C\r\x0E\x0F\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1A\x1B\x1C\x1D\x1E\x1F\x7F";
	return controls.find(ch) >= 0;
}

bool IsAsciiWhitespace(string ch)
{
	return ch == " " || ch == "\t" || ch == "\r" || ch == "\n" || ch == "\x0B" || ch == "\x0C";
}

string TrimWhitespace(string text)
{
	int start = 0;
	int end = text.length();
	while (start < end && IsAsciiWhitespace(text.substr(start, 1))) start++;
	while (end > start && IsAsciiWhitespace(text.substr(end - 1, 1))) end--;
	if (start == 0 && end == text.length()) return text;
	return start < end ? text.substr(start, end - start) : "";
}

bool ContainsControlChar(string text)
{
	for (int i = 0, len = text.length(); i < len; i++)
	{
		if (IsControlChar(text.substr(i, 1))) return true;
	}
	return false;
}

bool ContainsControlOrWhitespace(string text)
{
	for (int i = 0, len = text.length(); i < len; i++)
	{
		string ch = text.substr(i, 1);
		if (ch == " " || IsControlChar(ch)) return true;
	}
	return false;
}

string StripControlChars(string text)
{
	string ret = "";
	for (int i = 0, len = text.length(); i < len; i++)
	{
		string ch = text.substr(i, 1);
		if (!IsControlChar(ch)) ret += ch;
	}
	return ret;
}

int DigitValue(string ch)
{
	if (ch.length() != 1) return -1;
	string digits = "0123456789";
	return digits.find(ch);
}

bool IsAsciiAlphaNum(string ch)
{
	if (ch.length() != 1) return false;
	string chars = "abcdefghijklmnopqrstuvwxyz0123456789";
	return chars.find(ch) >= 0;
}

bool TryParseStrictPositiveInt(string text, int &out value)
{
	value = 0;
	int len = text.length();
	if (len == 0 || len > 9) return false;

	int firstDigit = DigitValue(text.substr(0, 1));
	if (firstDigit <= 0) return false;

	int num = firstDigit;
	for (int i = 1; i < len; i++)
	{
		int d = DigitValue(text.substr(i, 1));
		if (d < 0) return false;
		num = num * 10 + d;
	}

	value = num;
	return true;
}

bool TryParseStrictJsonNumber(string text, double &out value)
{
	value = 0.0;
	int len = text.length();
	if (len == 0 || len > 16) return false;

	int pos = 0;
	bool negative = false;
	if (text.substr(0, 1) == "-")
	{
		negative = true;
		pos = 1;
		if (pos >= len) return false;
	}

	int firstDigit = DigitValue(text.substr(pos, 1));
	if (firstDigit < 0) return false;

	double num = 0.0;
	if (firstDigit == 0)
	{
		pos++;
		if (pos < len && text.substr(pos, 1) != ".") return false;
	}
	else
	{
		while (pos < len)
		{
			int d = DigitValue(text.substr(pos, 1));
			if (d < 0) break;
			num = num * 10.0 + d;
			pos++;
		}
	}

	if (pos < len)
	{
		if (text.substr(pos, 1) != ".") return false;
		pos++;
		if (pos >= len) return false;

		double scale = 0.1;
		int fracDigits = 0;
		while (pos < len)
		{
			int d = DigitValue(text.substr(pos, 1));
			if (d < 0) return false;
			num += d * scale;
			scale *= 0.1;
			fracDigits++;
			pos++;
		}
		if (fracDigits == 0) return false;
	}

	if (pos != len) return false;
	value = negative ? -num : num;
	return true;
}

string SanitizeJsonNumber(string raw, string fallback, double minVal, double maxVal, bool exclusiveMin = false)
{
	string s = TrimWhitespace(raw);
	if (s.empty()) return fallback;
	if (minVal >= 0.0 && s.substr(0, 1) == "-") return fallback;

	double val = 0.0;
	if (!TryParseStrictJsonNumber(s, val)) return fallback;
	if ((exclusiveMin ? (val <= minVal) : (val < minVal)) || val > maxVal) return fallback;
	return s;
}

string SanitizeJsonPositiveInt(string raw, string fallback, int minVal, int maxVal)
{
	string s = TrimWhitespace(raw);
	int val = 0;
	if (!TryParseStrictPositiveInt(s, val)) return fallback;
	if (val < minVal || val > maxVal) return fallback;
	return s;
}

string AppendOptionalJsonNumber(string fieldName, string rawValue, string fallback, double minVal, double maxVal, bool exclusiveMin = false)
{
	string s = TrimWhitespace(rawValue);
	if (s.empty()) return "";
	return "\"" + fieldName + "\": " + SanitizeJsonNumber(s, fallback, minVal, maxVal, exclusiveMin) + ",";
}

string AppendOptionalJsonPositiveInt(string fieldName, string rawValue, string fallback, int minVal, int maxVal)
{
	string s = TrimWhitespace(rawValue);
	if (s.empty()) return "";
	return "\"" + fieldName + "\": " + SanitizeJsonPositiveInt(s, fallback, minVal, maxVal) + ",";
}

int GetEffectiveRequestTimeoutMs()
{
	if (RequestTimeoutMs <= 0) return 30000;
	if (RequestTimeoutMs < 1000) return 1000;
	if (RequestTimeoutMs > 300000) return 300000;
	return RequestTimeoutMs;
}

int GetEffectiveMaxQualityRetries()
{
	if (MaxQualityRetries <= 0) return 0;
	if (MaxQualityRetries > 5) return 5;
	return MaxQualityRetries;
}

int GetEffectiveMaxCacheItems()
{
	if (MaxCacheItems <= 0) return 0;
	if (MaxCacheItems > 4096) return 4096;
	return MaxCacheItems;
}

bool IsValidHostname(string hostLower)
{
	int len = hostLower.length();
	if (len == 0 || len > 253) return false;

	int labelLen = 0;
	string prevChar = "";
	for (int i = 0; i < len; i++)
	{
		string ch = hostLower.substr(i, 1);
		if (ch == ".")
		{
			if (labelLen == 0 || prevChar == "-") return false;
			labelLen = 0;
		}
		else if (IsAsciiAlphaNum(ch) || ch == "-")
		{
			if (labelLen == 0 && ch == "-") return false;
			labelLen++;
			if (labelLen > 63) return false;
		}
		else
		{
			return false;
		}
		prevChar = ch;
	}

	if (labelLen == 0 || prevChar == "-") return false;
	return true;
}

bool IsAllowedOpenRouterHost(string hostLower)
{
	if (hostLower == "openrouter.ai") return true;
	string suffix = ".openrouter.ai";
	int suffixLen = suffix.length();
	if (hostLower.length() > suffixLen && hostLower.substr(hostLower.length() - suffixLen) == suffix) return true;
	return false;
}

string NormalizeAndValidateEndpoint(string rawEndpoint)
{
	string url = TrimWhitespace(rawEndpoint);
	if (url.length() <= 8) return "";
	if (!IsAllAsciiVisible(url)) return "";
	if (url.find("\\") >= 0 || url.find("?") >= 0 || url.find("#") >= 0) return "";

	string scheme = ToAsciiLower(url.substr(0, 8));
	if (scheme != "https://") return "";

	int slashIdx = url.find("/", 8);
	string authority = slashIdx < 0 ? url.substr(8) : url.substr(8, slashIdx - 8);
	string path = slashIdx < 0 ? "" : url.substr(slashIdx);

	if (authority.empty() || authority.find("@") >= 0) return "";

	int colonIdx = authority.find(":");
	string host = colonIdx < 0 ? authority : authority.substr(0, colonIdx);
	string portPart = colonIdx < 0 ? "" : authority.substr(colonIdx + 1);
	if (colonIdx >= 0)
	{
		if (portPart.find(":") >= 0) return "";
		int port = 0;
		if (!TryParseStrictPositiveInt(portPart, port) || port < 1 || port > 65535) return "";
	}

	host = ToAsciiLower(host);
	if (!IsValidHostname(host)) return "";
	if (!AllowCustomEndpointHost && !IsAllowedOpenRouterHost(host)) return "";

	string pathLower = ToAsciiLower(path);
	if (pathLower.find("%00") >= 0 || pathLower.find("%0a") >= 0 || pathLower.find("%0d") >= 0) return "";
	if (pathLower.find("%2e") >= 0 || pathLower.find("%2f") >= 0 || pathLower.find("%5c") >= 0) return "";
	if (path.find("//") >= 0) return "";

	while (path.length() > 1 && path.substr(path.length() - 1, 1) == "/")
	{
		path = path.substr(0, path.length() - 1);
	}

	if (path == "/.." || path.find("/../") >= 0 || (path.length() >= 3 && path.substr(path.length() - 3) == "/..")) return "";
	if (path == "/." || path.find("/./") >= 0 || (path.length() >= 2 && path.substr(path.length() - 2) == "/.")) return "";

	if (path.empty() || path == "/") path = "/api/v1/chat/completions";
	else if (path == "/api/v1") path = "/api/v1/chat/completions";
	else if (path == "/v1") path = "/v1/chat/completions";

	string normalizedAuthority = host + (portPart.empty() ? "" : ":" + portPart);
	return "https://" + normalizedAuthority + path;
}

string SanitizeApiKey(string raw)
{
	string key = TrimWhitespace(raw);
	if (key.empty() || !IsAllAsciiVisible(key)) return "";
	return key;
}

string SanitizeHeaderValue(string raw)
{
	string value = TrimWhitespace(raw);
	if (value.empty() || !IsAllAsciiPrintable(value)) return "";
	return value;
}

string SanitizeRefererHeader(string raw)
{
	string value = TrimWhitespace(raw);
	if (value.empty() || !IsAllAsciiVisible(value) || value.find("\\") >= 0 || value.find("#") >= 0) return "";

	int prefixLen = 0;
	if (value.length() > 8)
	{
		string p8 = ToAsciiLower(value.substr(0, 8));
		if (p8 == "https://") prefixLen = 8;
	}
	if (prefixLen == 0 && value.length() > 7)
	{
		string p7 = ToAsciiLower(value.substr(0, 7));
		if (p7 == "http://") prefixLen = 7;
	}
	if (prefixLen == 0) return "";

	int authorityEnd = value.length();
	int slashIdx = value.find("/", prefixLen);
	int queryIdx = value.find("?", prefixLen);
	if (slashIdx >= 0 && slashIdx < authorityEnd) authorityEnd = slashIdx;
	if (queryIdx >= 0 && queryIdx < authorityEnd) authorityEnd = queryIdx;

	string authority = value.substr(prefixLen, authorityEnd - prefixLen);
	if (authority.empty() || authority.find("@") >= 0) return "";

	int colonIdx = authority.find(":");
	string host = colonIdx < 0 ? authority : authority.substr(0, colonIdx);
	string portPart = colonIdx < 0 ? "" : authority.substr(colonIdx + 1);
	if (colonIdx >= 0)
	{
		if (portPart.find(":") >= 0) return "";
		int port = 0;
		if (!TryParseStrictPositiveInt(portPart, port) || port < 1 || port > 65535) return "";
	}

	host = ToAsciiLower(host);
	if (!IsValidHostname(host)) return "";
	return value;
}

string GetEffectiveUserAgent()
{
	string ua = SanitizeHeaderValue(UserAgent);
	if (ua.empty()) return "PotPlayer-OpenRouter-Translate/1.0";
	return ua;
}

string SanitizeModelName(string raw, bool stripModelPrefix)
{
	string model = TrimWhitespace(StripControlChars(raw));
	if (stripModelPrefix && ToAsciiLower(model).find("model=") == 0)
	{
		model = TrimWhitespace(model.substr(6));
	}
	return model;
}

string SanitizeLangName(string raw)
{
	return TrimWhitespace(StripControlChars(raw));
}

bool IsRedactionBoundary(string ch)
{
	return ch == " " || ch == "\t" || ch == "\r" || ch == "\n" || ch == "\"" || ch == "'" || ch == ";" || ch == "," || ch == "&" || ch == "?" || ch == "(" || ch == ")" || ch == "[" || ch == "]" || ch == "{" || ch == "}" || ch == "<" || ch == ">" || ch == "=" || ch == ":" || ch == "/" || ch == "\\";
}

bool IsSecretDelimiter(string ch)
{
	return ch == " " || ch == "\t" || ch == "\r" || ch == "\n" || ch == "\"" || ch == "'" || ch == ";" || ch == "," || ch == "&" || ch == "#" || ch == ")" || ch == "]" || ch == "}" || ch == ">" || ch == "\\";
}

bool IsAuthScheme(string tokenLower)
{
	return tokenLower == "bearer" || tokenLower == "basic" || tokenLower == "token" || tokenLower == "apikey" || tokenLower == "api-key" || tokenLower == "digest" || tokenLower == "aws4-hmac-sha256" || tokenLower == "hmac" || tokenLower == "negotiate" || tokenLower == "ntlm" || tokenLower == "oauth";
}

string ReplaceAllCaseInsensitive(string text, string needle, string replacement)
{
	if (text.empty() || needle.empty()) return text;

	string needleLower = ToAsciiLower(needle);
	string lower = ToAsciiLower(text);

	string ret = "";
	int pos = 0;
	int needleLen = needleLower.length();

	while (pos < text.length())
	{
		int idx = lower.find(needleLower, pos);
		if (idx < 0)
		{
			ret += text.substr(pos);
			break;
		}

		ret += text.substr(pos, idx - pos);
		ret += replacement;
		pos = idx + needleLen;
	}

	return ret;
}

string RedactTokenWithPrefix(string text, string prefixLower, int minSuffixLen = 1)
{
	if (text.empty() || prefixLower.empty()) return text;

	string mask = "[REDACTED]";
	string lower = ToAsciiLower(text);
	string outText = "";
	int outPos = 0;
	int pos = 0;
	int len = text.length();
	int prefixLen = prefixLower.length();

	while (pos < len)
	{
		int idx = lower.find(prefixLower, pos);
		if (idx < 0) break;

		if (idx > 0 && idx != outPos && !IsRedactionBoundary(text.substr(idx - 1, 1)))
		{
			pos = idx + prefixLen;
			continue;
		}

		int valueEnd = idx + prefixLen;
		while (valueEnd < len)
		{
			string ch = text.substr(valueEnd, 1);
			if (IsSecretDelimiter(ch)) break;
			valueEnd++;
		}

		if (valueEnd - (idx + prefixLen) >= minSuffixLen)
		{
			outText += text.substr(outPos, idx - outPos) + mask;
			outPos = valueEnd;
			pos = valueEnd;
		}
		else
		{
			pos = idx + prefixLen;
		}
	}

	if (outPos == 0) return text;
	if (outPos < len) outText += text.substr(outPos);
	return outText;
}

bool TryParseQuotedParam(string text, int valueStart, string valQuote, string keyQuote, string mask, int &out newValueStart, string &out newValQuote, int &out forcedValueEnd)
{
	newValueStart = valueStart;
	newValQuote = valQuote;
	forcedValueEnd = -1;

	int len = text.length();
	int probeEnd = valueStart;
	while (probeEnd < len)
	{
		string ch = text.substr(probeEnd, 1);
		if (IsSecretDelimiter(ch)) break;
		probeEnd++;
	}

	if (probeEnd - 1 <= valueStart ||
		text.substr(probeEnd - 1, 1) != "=" ||
		text.substr(valueStart, probeEnd - 1 - valueStart).find("=") >= 0)
	{
		return false;
	}

	string innerQuote = "";
	if (probeEnd + 1 < len && (text.substr(probeEnd, 2) == "\\\"" || text.substr(probeEnd, 2) == "\\'"))
	{
		innerQuote = text.substr(probeEnd, 2);
	}
	else if (probeEnd < len && (text.substr(probeEnd, 1) == "\"" || text.substr(probeEnd, 1) == "'"))
	{
		innerQuote = text.substr(probeEnd, 1);
	}

	if (innerQuote.empty() || innerQuote == valQuote || (valQuote.empty() && innerQuote == keyQuote))
	{
		return false;
	}

	int candidateStart = probeEnd + innerQuote.length();
	int candidateEnd = candidateStart;
	if (candidateStart + mask.length() <= len && text.substr(candidateStart, mask.length()) == mask)
	{
		candidateEnd = candidateStart + mask.length();
	}
	else
	{
		while (candidateEnd < len)
		{
			string ch = text.substr(candidateEnd, 1);
			if (ch == "\r" || ch == "\n") break;
			if (innerQuote == "\"" || innerQuote == "'")
			{
				if (ch == "\\" && candidateEnd + 1 < len)
				{
					string nextCh = text.substr(candidateEnd + 1, 1);
					if (nextCh == "\"" || nextCh == "'" || nextCh == "\\")
					{
						candidateEnd += 2;
						continue;
					}
				}
				if (ch == innerQuote) break;
			}
			else
			{
				if (ch == "\\")
				{
					int bsCount = 0;
					while (candidateEnd + bsCount < len && text.substr(candidateEnd + bsCount, 1) == "\\")
					{
						bsCount++;
					}
					int afterBs = candidateEnd + bsCount;
					if (afterBs < len && (text.substr(afterBs, 1) == "\"" || text.substr(afterBs, 1) == "'"))
					{
						if (text.substr(candidateEnd, bsCount + 1) == innerQuote) break;
						if (bsCount >= 3 && bsCount % 2 == 1)
						{
							candidateEnd += bsCount + 1;
							continue;
						}
						if (bsCount >= 2 && bsCount % 2 == 0)
						{
							candidateEnd += bsCount;
							continue;
						}
					}
					else if (bsCount >= 2 && bsCount % 2 == 0)
					{
						candidateEnd += bsCount;
						continue;
					}
				}
				if ((innerQuote == "\\\"" && ch == "\"") || (innerQuote == "\\'" && ch == "'")) break;
				if ((valQuote == "\"" || valQuote == "'") && ch == valQuote) break;
			}
			candidateEnd++;
		}
	}

	if (candidateEnd + innerQuote.length() <= len &&
		text.substr(candidateEnd, innerQuote.length()) == innerQuote)
	{
		newValueStart = candidateStart;
		newValQuote = innerQuote;
		forcedValueEnd = candidateEnd;
		return true;
	}
	if (candidateEnd > candidateStart && !IsSecretDelimiter(text.substr(candidateStart, 1)))
	{
		newValueStart = candidateStart;
		newValQuote = innerQuote;
		return true;
	}
	return false;
}

string RedactAfterPrefix(string text, string prefixLower, bool requireBoundary, bool preserveAuthScheme)
{
	if (text.empty() || prefixLower.empty()) return text;

	string mask = "[REDACTED]";
	string lower = ToAsciiLower(text);
	string outText = "";
	int outPos = 0;
	int pos = 0;
	int len = text.length();
	int prefixLen = prefixLower.length();
	string lineQuote = "";
	int quoteScanPos = 0;

	while (pos < len)
	{
		int idx = lower.find(prefixLower, pos);
		if (idx < 0) break;

		while (quoteScanPos < idx)
		{
			string qch = text.substr(quoteScanPos, 1);
			if (qch == "\r" || qch == "\n")
			{
				lineQuote = "";
				quoteScanPos++;
				continue;
			}
			if (lineQuote.empty())
			{
				if (qch == "\"") lineQuote = "\"";
				else if (qch == "'" && (quoteScanPos == 0 || !IsAsciiAlphaNum(lower.substr(quoteScanPos - 1, 1)))) lineQuote = "'";
			}
			else
			{
				if (qch == "\\" && quoteScanPos + 1 < idx)
				{
					string nextQ = text.substr(quoteScanPos + 1, 1);
					if (nextQ != "\r" && nextQ != "\n")
					{
						quoteScanPos += 2;
						continue;
					}
				}
				if (qch == lineQuote) lineQuote = "";
			}
			quoteScanPos++;
		}

		if (requireBoundary && idx > 0 && idx != outPos && !IsRedactionBoundary(text.substr(idx - 1, 1)))
		{
			pos = idx + prefixLen;
			continue;
		}

		int valueStart = idx + prefixLen;
		while (valueStart < len)
		{
			string ch = text.substr(valueStart, 1);
			if (ch == " " || ch == "\t") valueStart++;
			else break;
		}

		int paramEqPos = -1;
		int paramProbe = valueStart;
		while (paramProbe < len)
		{
			string pch = text.substr(paramProbe, 1);
			if (pch == "=")
			{
				if (paramProbe > valueStart && paramProbe + 1 < len)
				{
					string afterEq = text.substr(paramProbe + 1, 1);
					bool isNameChar = (paramProbe - valueStart <= 32);
					for (int qi = valueStart; qi < paramProbe && isNameChar; qi++)
					{
						string qch = lower.substr(qi, 1);
						if (!IsAsciiAlphaNum(qch) && qch != "_" && qch != "-" && qch != ".") isNameChar = false;
					}
					if (isNameChar && !IsSecretDelimiter(afterEq) && afterEq != "=")
					{
						paramEqPos = paramProbe;
					}
				}
				break;
			}
			if (IsSecretDelimiter(pch)) break;
			paramProbe++;
		}
		if (paramEqPos >= 0)
		{
			valueStart = paramEqPos + 1;
			while (valueStart < len)
			{
				string ch = text.substr(valueStart, 1);
				if (ch == " " || ch == "\t") valueStart++;
				else break;
			}
		}

		string valQuote = "";
		if (valueStart + 1 < len && (text.substr(valueStart, 2) == "\\\"" || text.substr(valueStart, 2) == "\\'"))
		{
			valQuote = text.substr(valueStart, 2);
			valueStart += 2;
			while (valueStart < len)
			{
				string ch = text.substr(valueStart, 1);
				if (ch == " " || ch == "\t") valueStart++;
				else break;
			}
		}
		else if (valueStart < len)
		{
			string openQuote = text.substr(valueStart, 1);
			if (openQuote == "\"" || openQuote == "'")
			{
				valQuote = openQuote;
				valueStart++;
				while (valueStart < len)
				{
					string ch = text.substr(valueStart, 1);
					if (ch == " " || ch == "\t") valueStart++;
					else break;
				}
			}
		}

		if (preserveAuthScheme)
		{
			int schemeEnd = valueStart;
			while (schemeEnd < len)
			{
				string ch = text.substr(schemeEnd, 1);
				if (IsSecretDelimiter(ch)) break;
				schemeEnd++;
			}

			if (schemeEnd > valueStart && schemeEnd < len)
			{
				string nextCh = text.substr(schemeEnd, 1);
				if (nextCh == " " || nextCh == "\t")
				{
					string scheme = ToAsciiLower(text.substr(valueStart, schemeEnd - valueStart));
					if (IsAuthScheme(scheme))
					{
						valueStart = schemeEnd;
						while (valueStart < len)
						{
							string ch = text.substr(valueStart, 1);
							if (ch == " " || ch == "\t") valueStart++;
							else break;
						}

						if (valueStart + 1 < len && (text.substr(valueStart, 2) == "\\\"" || text.substr(valueStart, 2) == "\\'"))
						{
							valQuote = text.substr(valueStart, 2);
							valueStart += 2;
							while (valueStart < len)
							{
								string ch = text.substr(valueStart, 1);
								if (ch == " " || ch == "\t") valueStart++;
								else break;
							}
						}
						else if (valueStart < len)
						{
							string postSchemeQuote = text.substr(valueStart, 1);
							if (postSchemeQuote == "\"" || postSchemeQuote == "'")
							{
								valQuote = postSchemeQuote;
								valueStart++;
								while (valueStart < len)
								{
									string ch = text.substr(valueStart, 1);
									if (ch == " " || ch == "\t") valueStart++;
									else break;
								}
							}
						}
					}
				}
			}
		}

		int forcedValueEnd = -1;
		if (valQuote.empty())
		{
			int parsedStart = valueStart;
			string parsedQuote = valQuote;
			int parsedEnd = -1;
			if (TryParseQuotedParam(text, valueStart, lineQuote, "", mask, parsedStart, parsedQuote, parsedEnd))
			{
				valueStart = parsedStart;
				valQuote = parsedQuote;
				forcedValueEnd = parsedEnd;
			}
		}

		if (valueStart + mask.length() <= len && text.substr(valueStart, mask.length()) == mask)
		{
			pos = valueStart + mask.length();
			continue;
		}

		int valueEnd = valueStart;
		if (forcedValueEnd >= valueStart)
		{
			valueEnd = forcedValueEnd;
		}
		else
		{
			while (valueEnd < len)
			{
				string ch = text.substr(valueEnd, 1);
				if (valQuote == "\"" || valQuote == "'")
				{
					if (ch == "\\" && valueEnd + 1 < len)
					{
						string nextCh = text.substr(valueEnd + 1, 1);
						if (nextCh == "\"" || nextCh == "'" || nextCh == "\\")
						{
							valueEnd += 2;
							continue;
						}
					}
					if (!lineQuote.empty() && lineQuote != valQuote && ch == lineQuote) break;
					if (ch == "\r" || ch == "\n" || ch == valQuote) break;
					valueEnd++;
					continue;
				}
				else if (valQuote == "\\\"" || valQuote == "\\'")
				{
					if (ch == "\\")
					{
						int bsCount = 0;
						while (valueEnd + bsCount < len && text.substr(valueEnd + bsCount, 1) == "\\")
						{
							bsCount++;
						}
						int afterBs = valueEnd + bsCount;
						if (afterBs < len && (text.substr(afterBs, 1) == "\"" || text.substr(afterBs, 1) == "'"))
						{
							if (text.substr(valueEnd, bsCount + 1) == valQuote) break;
							if (bsCount >= 3 && bsCount % 2 == 1)
							{
								valueEnd += bsCount + 1;
								continue;
							}
							if (bsCount >= 2 && bsCount % 2 == 0)
							{
								valueEnd += bsCount;
								continue;
							}
						}
						else if (bsCount >= 2 && bsCount % 2 == 0)
						{
							valueEnd += bsCount;
							continue;
						}
						if (bsCount % 2 == 1 && afterBs < len)
						{
							string afterCh = text.substr(afterBs, 1);
							if (text.substr(valueEnd, bsCount + 1) != valQuote && afterCh != "\r" && afterCh != "\n")
							{
								valueEnd += bsCount + 1;
								continue;
							}
						}
						break;
					}
					if (ch == "\r" || ch == "\n") break;
					if ((valQuote == "\\\"" && ch == "\"") || (valQuote == "\\'" && ch == "'")) break;
					valueEnd++;
					continue;
				}
				if (IsSecretDelimiter(ch)) break;
				valueEnd++;
			}
		}

		if (valueEnd > valueStart)
		{
			outText += text.substr(outPos, valueStart - outPos) + mask;
			outPos = valueEnd;
			pos = valueEnd;
		}
		else
		{
			pos = valueStart > idx ? valueStart : idx + 1;
		}
	}

	if (outPos == 0) return text;
	if (outPos < len) outText += text.substr(outPos);
	return outText;
}

string RedactKeyValue(string text, string keyLower, string sep, bool requireQuotedKey, bool preserveAuthScheme, bool redactFullHeaderValue = false)
{
	if (text.empty() || keyLower.empty() || sep.empty()) return text;

	string mask = "[REDACTED]";
	string lower = ToAsciiLower(text);
	string outText = "";
	int outPos = 0;
	int pos = 0;
	int len = text.length();
	int keyLen = keyLower.length();
	int sepLen = sep.length();

	while (pos < len)
	{
		int idx = lower.find(keyLower, pos);
		if (idx < 0) break;

		string keyQuote = "";
		int keyStart = idx;
		if (idx >= 2 && idx - 2 >= outPos && (text.substr(idx - 2, 2) == "\\\"" || text.substr(idx - 2, 2) == "\\'"))
		{
			keyQuote = text.substr(idx - 2, 2);
			keyStart = idx - 2;
		}
		else if (idx >= 1 && idx - 1 >= outPos && (text.substr(idx - 1, 1) == "\"" || text.substr(idx - 1, 1) == "'"))
		{
			keyQuote = text.substr(idx - 1, 1);
			keyStart = idx - 1;
		}

		int afterKey = idx + keyLen;
		bool hasMatchingKeyQuote = false;
		if (!keyQuote.empty())
		{
			int qLen = keyQuote.length();
			if (afterKey + qLen <= len && text.substr(afterKey, qLen) == keyQuote)
			{
				if (keyStart == 0 || keyStart == outPos || IsRedactionBoundary(text.substr(keyStart - 1, 1)))
				{
					hasMatchingKeyQuote = true;
					afterKey += qLen;
				}
			}
		}

		if (!hasMatchingKeyQuote)
		{
			if (requireQuotedKey)
			{
				pos = idx + keyLen;
				continue;
			}
			if (idx > 0 && idx != outPos && !IsRedactionBoundary(text.substr(idx - 1, 1)))
			{
				pos = idx + keyLen;
				continue;
			}
		}

		int cursor = afterKey;
		while (cursor < len)
		{
			string ch = text.substr(cursor, 1);
			if (ch == " " || ch == "\t") cursor++;
			else break;
		}

		if (cursor + sepLen > len || text.substr(cursor, sepLen) != sep)
		{
			pos = idx + keyLen;
			continue;
		}
		cursor += sepLen;

		while (cursor < len)
		{
			string ch = text.substr(cursor, 1);
			if (ch == " " || ch == "\t") cursor++;
			else break;
		}

		string valQuote = "";
		int valueStart = cursor;
		if (valueStart + 1 < len && (text.substr(valueStart, 2) == "\\\"" || text.substr(valueStart, 2) == "\\'"))
		{
			valQuote = text.substr(valueStart, 2);
			valueStart += 2;
		}
		else if (valueStart < len && (text.substr(valueStart, 1) == "\"" || text.substr(valueStart, 1) == "'"))
		{
			valQuote = text.substr(valueStart, 1);
			valueStart++;
		}

		if (!valQuote.empty())
		{
			while (valueStart < len)
			{
				string ch = text.substr(valueStart, 1);
				if (ch == " " || ch == "\t") valueStart++;
				else break;
			}
		}

		bool isMultiParamScheme = redactFullHeaderValue;
		bool allowMultiParamSemicolon = redactFullHeaderValue;
		bool hadPostSchemeQuote = false;
		string outerValQuote = valQuote;
		int forcedValueEnd = -1;
		if (preserveAuthScheme)
		{
			int schemeEnd = valueStart;
			while (schemeEnd < len)
			{
				string ch = text.substr(schemeEnd, 1);
				if (IsSecretDelimiter(ch)) break;
				schemeEnd++;
			}

			if (schemeEnd > valueStart && schemeEnd < len)
			{
				string nextCh = text.substr(schemeEnd, 1);
				if (nextCh == " " || nextCh == "\t")
				{
					string scheme = ToAsciiLower(text.substr(valueStart, schemeEnd - valueStart));
					if (IsAuthScheme(scheme))
					{
						valueStart = schemeEnd;
						while (valueStart < len)
						{
							string ch = text.substr(valueStart, 1);
							if (ch == " " || ch == "\t") valueStart++;
							else break;
						}

						if (scheme == "digest" || scheme == "aws4-hmac-sha256" || scheme == "oauth")
						{
							isMultiParamScheme = true;
							allowMultiParamSemicolon = (scheme == "aws4-hmac-sha256");
						}
						else
						{
							if (valueStart + 1 < len && (text.substr(valueStart, 2) == "\\\"" || text.substr(valueStart, 2) == "\\'"))
							{
								hadPostSchemeQuote = true;
								valQuote = text.substr(valueStart, 2);
								valueStart += 2;
								while (valueStart < len)
								{
									string ch = text.substr(valueStart, 1);
									if (ch == " " || ch == "\t") valueStart++;
									else break;
								}
							}
							else if (valueStart < len && (text.substr(valueStart, 1) == "\"" || text.substr(valueStart, 1) == "'"))
							{
								hadPostSchemeQuote = true;
								valQuote = text.substr(valueStart, 1);
								valueStart++;
								while (valueStart < len)
								{
									string ch = text.substr(valueStart, 1);
									if (ch == " " || ch == "\t") valueStart++;
									else break;
								}
							}

							if (!hadPostSchemeQuote && scheme != "basic" && scheme != "negotiate" && scheme != "ntlm")
							{
								int parsedStart = valueStart;
								string parsedQuote = valQuote;
								int parsedEnd = -1;
								if (TryParseQuotedParam(text, valueStart, valQuote, keyQuote, mask, parsedStart, parsedQuote, parsedEnd))
								{
									hadPostSchemeQuote = true;
									valueStart = parsedStart;
									valQuote = parsedQuote;
									forcedValueEnd = parsedEnd;
								}
							}
						}
					}
				}
			}
		}

		if (valueStart + mask.length() <= len && text.substr(valueStart, mask.length()) == mask)
		{
			pos = valueStart + mask.length();
			continue;
		}

		int valueEnd = valueStart;
		if (forcedValueEnd >= valueStart)
		{
			valueEnd = forcedValueEnd;
		}
		else if (isMultiParamScheme)
		{
			string innerQuote = "";
			while (valueEnd < len)
			{
				string ch = text.substr(valueEnd, 1);
				if (ch == "\r" || ch == "\n") break;

				if (!innerQuote.empty())
				{
					if (valueEnd + innerQuote.length() <= len && text.substr(valueEnd, innerQuote.length()) == innerQuote)
					{
						valueEnd += innerQuote.length();
						innerQuote = "";
						continue;
					}
					if (ch == "\\" && valueEnd + 1 < len)
					{
						valueEnd += 2;
						continue;
					}
					valueEnd++;
					continue;
				}

				if (ch == "\\")
				{
					int bsCount = 0;
					while (valueEnd + bsCount < len && text.substr(valueEnd + bsCount, 1) == "\\")
					{
						bsCount++;
					}
					int afterBs = valueEnd + bsCount;
					if (afterBs < len && (text.substr(afterBs, 1) == "\"" || text.substr(afterBs, 1) == "'"))
					{
						string qSeq = text.substr(valueEnd, bsCount + 1);
						if (!valQuote.empty() && qSeq == valQuote) break;
						if (bsCount % 2 == 1)
						{
							innerQuote = qSeq;
							valueEnd += qSeq.length();
							continue;
						}
					}
					valueEnd += bsCount;
					continue;
				}

				if (!valQuote.empty() && valueEnd + valQuote.length() <= len && text.substr(valueEnd, valQuote.length()) == valQuote)
				{
					break;
				}

				if (ch == "}" || ch == "]" || ch == ">" || (ch == ";" && !allowMultiParamSemicolon)) break;

				if (ch == "\"" || ch == "'")
				{
					innerQuote = ch;
					valueEnd++;
					continue;
				}

				valueEnd++;
			}
		}
		else
		{
			while (valueEnd < len)
			{
				string ch = text.substr(valueEnd, 1);
				if (valQuote == "\"" || valQuote == "'")
				{
					if (hadPostSchemeQuote && !outerValQuote.empty() && outerValQuote != valQuote &&
						valueEnd + outerValQuote.length() <= len &&
						text.substr(valueEnd, outerValQuote.length()) == outerValQuote)
					{
						break;
					}
					if (ch == "\\" && valueEnd + 1 < len)
					{
						string nextCh = text.substr(valueEnd + 1, 1);
						if (nextCh == "\"" || nextCh == "'" || nextCh == "\\")
						{
							valueEnd += 2;
							continue;
						}
					}
					if (ch == "\r" || ch == "\n" || ch == valQuote) break;
					valueEnd++;
					continue;
				}
				else if (valQuote == "\\\"" || valQuote == "\\'")
				{
					if (ch == "\\")
					{
						int bsCount = 0;
						while (valueEnd + bsCount < len && text.substr(valueEnd + bsCount, 1) == "\\")
						{
							bsCount++;
						}
						int afterBs = valueEnd + bsCount;
						if (afterBs < len && (text.substr(afterBs, 1) == "\"" || text.substr(afterBs, 1) == "'"))
						{
							if (text.substr(valueEnd, bsCount + 1) == valQuote) break;
							if (bsCount >= 3 && bsCount % 2 == 1)
							{
								valueEnd += bsCount + 1;
								continue;
							}
							if (bsCount >= 2 && bsCount % 2 == 0)
							{
								valueEnd += bsCount;
								continue;
							}
						}
						else if (bsCount >= 2 && bsCount % 2 == 0)
						{
							valueEnd += bsCount;
							continue;
						}
						if (bsCount % 2 == 1 && afterBs < len)
						{
							string afterCh = text.substr(afterBs, 1);
							if (text.substr(valueEnd, bsCount + 1) != valQuote && afterCh != "\r" && afterCh != "\n")
							{
								valueEnd += bsCount + 1;
								continue;
							}
						}
						break;
					}
					if (ch == "\r" || ch == "\n") break;
					if ((valQuote == "\\\"" && ch == "\"") || (valQuote == "\\'" && ch == "'")) break;
					valueEnd++;
					continue;
				}
				if (IsSecretDelimiter(ch)) break;
				valueEnd++;
			}
		}

		if (valueEnd > valueStart)
		{
			outText += text.substr(outPos, valueStart - outPos) + mask;
			outPos = valueEnd;
			pos = valueEnd;
		}
		else
		{
			pos = valueStart > idx ? valueStart : idx + 1;
		}
	}

	if (outPos == 0) return text;
	if (outPos < len) outText += text.substr(outPos);
	return outText;
}

bool IsUrlAuthorityTerminator(string ch)
{
	return ch == " " || ch == "\t" || ch == "\r" || ch == "\n" || ch == "/" || ch == "?" || ch == "#" || ch == "\\" || ch == "\"" || ch == "<" || ch == ">" || ch == "{" || ch == "}" || ch == "[" || ch == "]";
}

string RedactUrlUserInfo(string text)
{
	string mask = "[REDACTED]";
	int pos = 0;

	while (pos < text.length())
	{
		int plainSep = text.find("://", pos);
		int escapedSep = text.find(":\\/\\/", pos);
		int schemeSep = -1;
		int sepLen = 0;

		if (plainSep >= 0 && (escapedSep < 0 || plainSep < escapedSep))
		{
			schemeSep = plainSep;
			sepLen = 3;
		}
		else if (escapedSep >= 0)
		{
			schemeSep = escapedSep;
			sepLen = 5;
		}
		else
		{
			break;
		}

		int authorityStart = schemeSep + sepLen;
		int authorityEnd = authorityStart;
		while (authorityEnd < text.length())
		{
			if (IsUrlAuthorityTerminator(text.substr(authorityEnd, 1))) break;
			authorityEnd++;
		}

		string authority = text.substr(authorityStart, authorityEnd - authorityStart);
		int atIdx = -1;
		int searchPos = 0;
		while (searchPos < authority.length())
		{
			int found = authority.find("@", searchPos);
			if (found < 0) break;
			atIdx = found;
			searchPos = found + 1;
		}

		if (atIdx > 0)
		{
			int userInfoEnd = authorityStart + atIdx;
			string userInfo = text.substr(authorityStart, atIdx);
			if (userInfo != mask)
			{
				text = text.substr(0, authorityStart) + mask + text.substr(userInfoEnd);
				pos = authorityStart + mask.length() + 1;
				continue;
			}
		}

		pos = authorityEnd > authorityStart ? authorityEnd : authorityStart;
	}

	return text;
}

string RedactSecrets(string message)
{
	if (message.empty()) return message;

	if (!api_key.empty())
	{
		message.replace(api_key, "[REDACTED]");
		if (api_key.length() >= 8)
		{
			message = ReplaceAllCaseInsensitive(message, api_key, "[REDACTED]");
		}

		string escapedKey = EscapeJson(api_key);
		if (!escapedKey.empty() && escapedKey != api_key)
		{
			message.replace(escapedKey, "[REDACTED]");
			if (escapedKey.length() >= 8)
			{
				message = ReplaceAllCaseInsensitive(message, escapedKey, "[REDACTED]");
			}
		}

		string cleanedKey = TrimWhitespace(StripControlChars(api_key));
		if (!cleanedKey.empty() && cleanedKey != api_key)
		{
			message.replace(cleanedKey, "[REDACTED]");
			if (cleanedKey.length() >= 8)
			{
				message = ReplaceAllCaseInsensitive(message, cleanedKey, "[REDACTED]");
			}

			string escapedCleanedKey = EscapeJson(cleanedKey);
			if (!escapedCleanedKey.empty() && escapedCleanedKey != cleanedKey && escapedCleanedKey != api_key && escapedCleanedKey != escapedKey)
			{
				message.replace(escapedCleanedKey, "[REDACTED]");
				if (escapedCleanedKey.length() >= 8)
				{
					message = ReplaceAllCaseInsensitive(message, escapedCleanedKey, "[REDACTED]");
				}
			}
		}
	}

	message = RedactUrlUserInfo(message);
	message = RedactTokenWithPrefix(message, "sk-or-");
	message = RedactTokenWithPrefix(message, "sk-proj-");
	message = RedactTokenWithPrefix(message, "sk-ant-");
	message = RedactTokenWithPrefix(message, "sk-svcacct-");
	message = RedactTokenWithPrefix(message, "gsk_");
	message = RedactTokenWithPrefix(message, "hf_");
	message = RedactTokenWithPrefix(message, "xai-");
	message = RedactTokenWithPrefix(message, "ghp_");
	message = RedactTokenWithPrefix(message, "gho_");
	message = RedactTokenWithPrefix(message, "github_pat_");
	message = RedactTokenWithPrefix(message, "sk-", 16);
	message = RedactKeyValue(message, "authorization", ":", false, true);
	message = RedactKeyValue(message, "proxy-authorization", ":", false, true);
	message = RedactKeyValue(message, "cookie", ":", false, false, true);
	message = RedactKeyValue(message, "set-cookie", ":", false, false, true);
	message = RedactKeyValue(message, "x-api-key", ":", false, true);
	message = RedactKeyValue(message, "api-key", ":", false, true);
	message = RedactKeyValue(message, "api_key", ":", false, true);
	message = RedactKeyValue(message, "apikey", ":", false, true);
	message = RedactKeyValue(message, "x-auth-token", ":", false, true);
	message = RedactKeyValue(message, "access_token", ":", false, true);
	message = RedactKeyValue(message, "auth_token", ":", false, true);
	message = RedactKeyValue(message, "refresh_token", ":", false, true);
	message = RedactKeyValue(message, "client_secret", ":", false, true);
	message = RedactKeyValue(message, "token", ":", true, true);
	message = RedactKeyValue(message, "secret", ":", true, true);
	message = RedactKeyValue(message, "password", ":", true, true);
	message = RedactKeyValue(message, "passwd", ":", true, true);
	message = RedactAfterPrefix(message, "bearer ", true, false);
	message = RedactAfterPrefix(message, "bearer\t", true, false);
	message = RedactKeyValue(message, "x-api-key", "=", false, false);
	message = RedactKeyValue(message, "x-auth-token", "=", false, false);
	message = RedactKeyValue(message, "api_key", "=", false, false);
	message = RedactKeyValue(message, "apikey", "=", false, false);
	message = RedactKeyValue(message, "api-key", "=", false, false);
	message = RedactKeyValue(message, "access_token", "=", false, false);
	message = RedactKeyValue(message, "auth_token", "=", false, false);
	message = RedactKeyValue(message, "refresh_token", "=", false, false);
	message = RedactKeyValue(message, "client_secret", "=", false, false);
	message = RedactKeyValue(message, "token", "=", false, false);
	message = RedactKeyValue(message, "key", "=", false, false);
	message = RedactKeyValue(message, "secret", "=", false, false);
	message = RedactKeyValue(message, "password", "=", false, false);
	message = RedactKeyValue(message, "passwd", "=", false, false);
	return message;
}

bool IsUtf8ContinuationByte(string ch)
{
	if (ch.length() != 1) return false;
	string contBytes = "\x80\x81\x82\x83\x84\x85\x86\x87\x88\x89\x8A\x8B\x8C\x8D\x8E\x8F\x90\x91\x92\x93\x94\x95\x96\x97\x98\x99\x9A\x9B\x9C\x9D\x9E\x9F\xA0\xA1\xA2\xA3\xA4\xA5\xA6\xA7\xA8\xA9\xAA\xAB\xAC\xAD\xAE\xAF\xB0\xB1\xB2\xB3\xB4\xB5\xB6\xB7\xB8\xB9\xBA\xBB\xBC\xBD\xBE\xBF";
	return contBytes.find(ch) >= 0;
}

string CapUtf8Bytes(string text, int maxBytes = 512)
{
	if (maxBytes <= 0) return "";
	if (text.length() <= maxBytes) return text;
	if (maxBytes <= 3)
	{
		int shortCut = maxBytes;
		while (shortCut > 0 && IsUtf8ContinuationByte(text.substr(shortCut, 1))) shortCut--;
		return text.substr(0, shortCut);
	}

	int cut = maxBytes - 3;
	while (cut > 0 && IsUtf8ContinuationByte(text.substr(cut, 1))) cut--;
	return text.substr(0, cut) + "...";
}

string DebugReturn(string message)
{
	if (DebugMode) return "[OpenRouter translator] " + CapUtf8Bytes(RedactSecrets(message));
	return "";
}

string BuildCacheKey(string endpoint, string text, string SrcLang, string DstLang)
{
	string dataPolicy = DenyProviderDataCollection ? "deny" : "allow";
	string zdrPolicy = RequireZeroDataRetention ? "zdr" : "default";
	return endpoint + "\n" + runtime_model + "\n" + dataPolicy + "\n" + zdrPolicy + "\n" + SrcLang + "\n" + DstLang + "\n" + text;
}

string GetCachedTranslation(string key)
{
	if (!EnableSubtitleCache || GetEffectiveMaxCacheItems() <= 0) return "";

	for (int i = 0, len = CacheKeys.size(); i < len; i++)
	{
		if (CacheKeys[i] == key) return CacheValues[i];
	}

	return "";
}

void PutCachedTranslation(string key, string value)
{
	int maxItems = GetEffectiveMaxCacheItems();
	if (!EnableSubtitleCache || maxItems <= 0 || key.empty() || value.empty()) return;

	for (int i = 0, len = CacheKeys.size(); i < len; i++)
	{
		if (CacheKeys[i] == key)
		{
			CacheValues[i] = value;
			return;
		}
	}

	while (CacheKeys.size() >= maxItems && CacheKeys.size() > 0)
	{
		CacheKeys.removeAt(0);
		CacheValues.removeAt(0);
	}

	CacheKeys.insertLast(key);
	CacheValues.insertLast(value);
}

bool IsAsciiAlpha(string ch)
{
	if (ch.length() != 1) return false;
	string chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
	return chars.find(ch) >= 0;
}

bool IsHtmlTagNameChar(string ch)
{
	if (ch.length() != 1) return false;
	string chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.-:";
	return chars.find(ch) >= 0;
}

bool IsSupportedSubtitleHtmlTag(string tagLower)
{
	return tagLower == "b" || tagLower == "i" || tagLower == "u" || tagLower == "s" ||
		tagLower == "font" || tagLower == "br" || tagLower == "ruby" || tagLower == "rt" ||
		tagLower == "rp" || tagLower == "span" || tagLower == "sub" || tagLower == "sup" ||
		tagLower == "em" || tagLower == "strong" || tagLower == "small" || tagLower == "big" ||
		tagLower == "p" || tagLower == "div" || tagLower == "hr" || tagLower == "mark" ||
		tagLower == "del" || tagLower == "ins" || tagLower == "c" || tagLower == "v" ||
		tagLower == "lang" || tagLower == "a";
}

int FindHtmlTagEnd(string text, int start)
{
	int len = text.length();
	if (start < 0 || start + 2 >= len || text.substr(start, 1) != "<") return -1;

	int i = start + 1;
	bool isClosing = false;
	if (text.substr(i, 1) == "/")
	{
		isClosing = true;
		i++;
		if (i >= len) return -1;
	}

	int nameStart = i;
	if (!IsAsciiAlpha(text.substr(i, 1))) return -1;
	i++;
	while (i < len && IsHtmlTagNameChar(text.substr(i, 1))) i++;
	if (i >= len) return -1;

	string rawName = text.substr(nameStart, i - nameStart);
	int dotIdx = rawName.find(".");
	string baseName = ToAsciiLower(dotIdx >= 0 ? rawName.substr(0, dotIdx) : rawName);
	if (!IsSupportedSubtitleHtmlTag(baseName)) return -1;

	if (isClosing)
	{
		while (i < len)
		{
			string ws = text.substr(i, 1);
			if (ws == " " || ws == "\t") i++;
			else break;
		}
		if (i < len && text.substr(i, 1) == ">") return i;
		return -1;
	}

	string nextCh = text.substr(i, 1);
	if (nextCh == ">") return i;
	if (nextCh == "/")
	{
		if (i + 1 < len && text.substr(i + 1, 1) == ">") return i + 1;
		return -1;
	}
	if (nextCh != " " && nextCh != "\t") return -1;

	int attrStart = i;
	string quote = "";
	string prevNonSpace = "";
	bool hasEqualsOutsideQuotes = false;
	while (i < len)
	{
		string ch = text.substr(i, 1);
		if (ch == "\n" || ch == "\r") return -1;
		if (!quote.empty())
		{
			if (ch == quote) quote = "";
		}
		else
		{
			if (ch == "\"" || (ch == "'" && prevNonSpace == "=")) quote = ch;
			else if (ch == "=") hasEqualsOutsideQuotes = true;
			else if (ch == "<") return -1;
			else if (ch == ">")
			{
				bool endsSelfClosing = (i > attrStart && text.substr(i - 1, 1) == "/");
				if (baseName == "v" || baseName == "lang" || hasEqualsOutsideQuotes || endsSelfClosing) return i;
				return -1;
			}
		}
		if (ch != " " && ch != "\t") prevNonSpace = ch;
		i++;
	}

	return -1;
}

int FindAssTagEnd(string text, int start)
{
	int len = text.length();
	if (start < 0 || start + 2 >= len || text.substr(start, 2) != "{\\") return -1;

	int limit = start + 2048;
	if (limit > len) limit = len;

	for (int i = start + 2; i < limit; i++)
	{
		string ch = text.substr(i, 1);
		if (ch == "}") return i;
		if (ch == "{" || ch == "\n" || ch == "\r") return -1;
	}

	return -1;
}

bool IsWindowsPathToken(string tok)
{
	int start = 0;
	int len = tok.length();
	while (start < len)
	{
		string ch = tok.substr(start, 1);
		if (ch == "\"" || ch == "'" || ch == "(" || ch == "[" || ch == "{" || ch == "<" || ch == ">" ||
			ch == "=" || ch == "," || ch == ";" || ch == "/" || ch == ":") start++;
		else break;
	}
	int rem = len - start;
	if (rem >= 2 && tok.substr(start, 2) == "\\\\") return true;
	if (rem >= 3 && IsAsciiAlpha(tok.substr(start, 1)) && tok.substr(start + 1, 2) == ":\\") return true;
	return false;
}

bool IsWindowsPathTokenSpan(string text, int slashPos, int &out tokEnd)
{
	tokEnd = -1;
	int len = text.length();
	if (slashPos < 0 || slashPos >= len) return false;
	if (slashPos > 0 && text.substr(slashPos - 1, 1) == "\\") return true;

	int tokStart = slashPos;
	while (tokStart > 0)
	{
		string ch = text.substr(tokStart - 1, 1);
		if (ch == " " || ch == "\t" || ch == "\r" || ch == "\n" ||
			ch == "=" || ch == "," || ch == ";" || ch == "/" ||
			ch == "\"" || ch == "'" || ch == "(" || ch == "[" || ch == "{" || ch == "<" || ch == ">")
		{
			break;
		}
		if (ch == ":")
		{
			bool isDriveColon = tokStart >= 2 && IsAsciiAlpha(text.substr(tokStart - 2, 1)) && tokStart < len && text.substr(tokStart, 1) == "\\";
			if (!isDriveColon) break;
		}
		if (ch == "N" && tokStart >= 2 && text.substr(tokStart - 2, 1) == "\\") break;
		tokStart--;
	}
	tokEnd = slashPos + 2;
	if (tokEnd > len) tokEnd = len;
	while (tokEnd < len)
	{
		string ch = text.substr(tokEnd, 1);
		if (ch == " " || ch == "\t" || ch == "\r" || ch == "\n" ||
			ch == "<" || ch == ">" || ch == "," || ch == ";" || ch == "=" || ch == "/" ||
			ch == "\"" || ch == "'" || ch == "(" || ch == ")" || ch == "[" || ch == "]" || ch == "{" || ch == "}")
		{
			break;
		}
		tokEnd++;
	}
	string tok = text.substr(tokStart, tokEnd - tokStart);
	return IsWindowsPathToken(tok);
}

int FindAssEscapeStart(string text, int pos, bool hasAssOverride)
{
	int len = text.length();
	int searchPos = pos;
	int cachedTokEnd = -1;
	bool cachedIsPath = false;

	while (searchPos + 1 < len)
	{
		int bs = text.find("\\", searchPos);
		if (bs < 0 || bs + 1 >= len) return -1;

		string nextCh = text.substr(bs + 1, 1);
		bool isMatch = hasAssOverride ? (nextCh == "N" || nextCh == "n" || nextCh == "h") : (nextCh == "N");

		if (isMatch)
		{
			if (hasAssOverride) return bs;

			if (!(bs > 0 && text.substr(bs - 1, 1) == "\\"))
			{
				bool isPath = false;
				if (bs < cachedTokEnd)
				{
					isPath = cachedIsPath;
				}
				else
				{
					int tokEnd = -1;
					isPath = IsWindowsPathTokenSpan(text, bs, tokEnd);
					cachedTokEnd = tokEnd;
					cachedIsPath = isPath;
				}
				if (!isPath) return bs;
			}
		}

		searchPos = bs + 1;
	}

	return -1;
}

string ProtectMarkup(string text, array<string> &inout protectedParts, array<string> &inout protectedTokens, bool &out protectionOverflow)
{
	protectionOverflow = false;
	if (!ProtectSubtitleMarkup) return text;

	string ret = "";
	int pos = 0;
	int len = text.length();
	int nextTokenIdx = 0;
	int tokenCount = ProtectionTokens.size();
	string lowerText = ToAsciiLower(text);
	bool hasAssOverride = text.find("{\\") >= 0;
	int htmlStart = -2;
	int assStart = -2;
	int assEscStart = -2;

	while (pos < len)
	{
		if (htmlStart != -1 && htmlStart < pos) htmlStart = text.find("<", pos);
		if (assStart != -1 && assStart < pos) assStart = text.find("{\\", pos);
		if (assEscStart != -1 && assEscStart < pos) assEscStart = FindAssEscapeStart(text, pos, hasAssOverride);
		int start = -1;
		int kind = 0;

		if (htmlStart >= 0)
		{
			start = htmlStart;
			kind = 1;
		}
		if (assStart >= 0 && (start < 0 || assStart < start))
		{
			start = assStart;
			kind = 2;
		}
		if (assEscStart >= 0 && (start < 0 || assEscStart < start))
		{
			start = assEscStart;
			kind = 3;
		}

		if (start < 0)
		{
			ret += text.substr(pos);
			break;
		}

		int end = -1;
		if (kind == 1) end = FindHtmlTagEnd(text, start);
		else if (kind == 2) end = FindAssTagEnd(text, start);
		else end = start + 1;

		if (end < 0)
		{
			int skipLen = (kind == 2) ? 2 : 1;
			ret += text.substr(pos, start - pos + skipLen);
			pos = start + skipLen;
			continue;
		}

		while (nextTokenIdx < tokenCount && lowerText.find(ToAsciiLower(ProtectionTokens[nextTokenIdx])) >= 0)
		{
			nextTokenIdx++;
		}

		if (nextTokenIdx >= tokenCount)
		{
			protectionOverflow = true;
			break;
		}

		ret += text.substr(pos, start - pos);
		string token = ProtectionTokens[nextTokenIdx];
		nextTokenIdx++;
		protectedParts.insertLast(text.substr(start, end - start + 1));
		protectedTokens.insertLast(token);
		ret += token;
		pos = end + 1;
	}

	return ret;
}

string RestoreMarkup(string text, array<string> &in protectedParts, array<string> &in protectedTokens)
{
	if (!ProtectSubtitleMarkup) return text;

	for (int i = 0, len = protectedParts.size(); i < len; i++)
	{
		text.replace(protectedTokens[i], protectedParts[i]);
	}

	return text;
}

bool HasInvalidProtectedTokens(string text, array<string> &in protectedParts, array<string> &in protectedTokens, string originalText)
{
	if (!ProtectSubtitleMarkup) return false;

	int textLen = text.length();
	int tokCount = protectedTokens.size();
	array<int> tokenPositions;
	for (int i = 0; i < tokCount; i++)
	{
		string token = protectedTokens[i];
		int firstPos = text.find(token, 0);
		if (firstPos < 0) return true;
		int nextSearch = firstPos + token.length();
		if (nextSearch < textLen && text.find(token, nextSearch) >= 0) return true;
		tokenPositions.insertLast(firstPos);
	}

	array<string> openTagNames;
	array<int> openTagIndices;
	int partCount = protectedParts.size();
	for (int i = 0; i < partCount && i < tokCount; i++)
	{
		string part = protectedParts[i];
		int pLen = part.length();
		if (pLen < 3 || part.substr(0, 1) != "<" || part.substr(pLen - 1, 1) != ">") continue;
		if (part.substr(pLen - 2, 2) == "/>") continue;

		bool isClosing = part.substr(1, 1) == "/";
		int nameStart = isClosing ? 2 : 1;
		int idx = nameStart;
		while (idx < pLen && IsHtmlTagNameChar(part.substr(idx, 1))) idx++;
		if (idx <= nameStart) continue;

		string rawName = part.substr(nameStart, idx - nameStart);
		int dotIdx = rawName.find(".");
		string baseName = ToAsciiLower(dotIdx >= 0 ? rawName.substr(0, dotIdx) : rawName);
		if (baseName == "br" || baseName == "hr") continue;

		if (!isClosing)
		{
			openTagNames.insertLast(baseName);
			openTagIndices.insertLast(i);
		}
		else
		{
			for (int k = openTagNames.size() - 1; k >= 0; k--)
			{
				if (openTagNames[k] == baseName)
				{
					int openIdx = openTagIndices[k];
					if (tokenPositions[openIdx] >= tokenPositions[i]) return true;
					openTagNames.removeAt(k);
					openTagIndices.removeAt(k);
					break;
				}
			}
		}
	}

	string lowerText = ToAsciiLower(text);
	string lowerOrig = ToAsciiLower(originalText);
	int scanPos = 0;
	int lowerLen = lowerText.length();
	while (scanPos < lowerLen)
	{
		int found = lowerText.find("__pot_tag_", scanPos);
		if (found < 0) break;

		int endIdx = found + 10;
		while (endIdx < lowerLen && IsAsciiAlphaNum(lowerText.substr(endIdx, 1))) endIdx++;

		if (endIdx > found + 10 && endIdx + 2 <= lowerLen && lowerText.substr(endIdx, 2) == "__")
		{
			int tokLen = endIdx + 2 - found;
			string rawCandidate = text.substr(found, tokLen);
			string lowerCandidate = lowerText.substr(found, tokLen);

			bool isUsed = false;
			for (int j = 0; j < tokCount; j++)
			{
				if (protectedTokens[j] == rawCandidate)
				{
					isUsed = true;
					break;
				}
			}
			if (!isUsed && lowerOrig.find(lowerCandidate) < 0) return true;
			scanPos = endIdx;
		}
		else
		{
			scanPos = found + 9;
		}
	}

	return false;
}

bool HasTranslatableText(string requestText, array<string> &in protectedTokens)
{
	string visible = requestText;
	for (int i = 0, len = protectedTokens.size(); i < len; i++)
	{
		visible.replace(protectedTokens[i], "");
	}
	visible = TrimWhitespace(visible);
	return !visible.empty();
}

string ServerLogin(string User, string Pass)
{
	runtime_model = SanitizeModelName(User, true);
	if (runtime_model.empty()) runtime_model = SanitizeModelName(DefaultModel, false);

	api_key = SanitizeApiKey(Pass);
	last_error = "";
	ClearCache();

	if (api_key.empty())
	{
		runtime_model = "";
		return "fail";
	}
	return "200 ok";
}

void ServerLogout()
{
	runtime_model = "";
	api_key = "";
	last_error = "";
	ClearCache();
}

void OnFinalize()
{
	ServerLogout();
}

array<string> GetSrcLangs()
{
	array<string> ret = LangTable;
	return ret;
}

array<string> GetDstLangs()
{
	array<string> ret = LangTable;
	ret.erase(0);
	return ret;
}

string EscapeJson(string text)
{
	text.replace("\\", "\\\\");
	text.replace("\"", "\\\"");
	string nul = "\x00";
	if (nul.length() == 1) text.replace(nul, "\\u0000");
	text.replace("\x01", "\\u0001");
	text.replace("\x02", "\\u0002");
	text.replace("\x03", "\\u0003");
	text.replace("\x04", "\\u0004");
	text.replace("\x05", "\\u0005");
	text.replace("\x06", "\\u0006");
	text.replace("\x07", "\\u0007");
	text.replace("\x08", "\\b");
	text.replace("\t", "\\t");
	text.replace("\n", "\\n");
	text.replace("\x0B", "\\u000b");
	text.replace("\x0C", "\\f");
	text.replace("\r", "\\r");
	text.replace("\x0E", "\\u000e");
	text.replace("\x0F", "\\u000f");
	text.replace("\x10", "\\u0010");
	text.replace("\x11", "\\u0011");
	text.replace("\x12", "\\u0012");
	text.replace("\x13", "\\u0013");
	text.replace("\x14", "\\u0014");
	text.replace("\x15", "\\u0015");
	text.replace("\x16", "\\u0016");
	text.replace("\x17", "\\u0017");
	text.replace("\x18", "\\u0018");
	text.replace("\x19", "\\u0019");
	text.replace("\x1A", "\\u001a");
	text.replace("\x1B", "\\u001b");
	text.replace("\x1C", "\\u001c");
	text.replace("\x1D", "\\u001d");
	text.replace("\x1E", "\\u001e");
	text.replace("\x1F", "\\u001f");
	return text;
}

string DecodeCommonUrlEscapes(string text)
{
	text.replace("%09", "\t");
	text.replace("%0A", "\n");
	text.replace("%0a", "\n");
	text.replace("%0D", "\r");
	text.replace("%0d", "\r");
	text.replace("%20", " ");
	text.replace("%21", "!");
	text.replace("%22", "\"");
	text.replace("%23", "#");
	text.replace("%24", "$");
	text.replace("%26", "&");
	text.replace("%27", "'");
	text.replace("%28", "(");
	text.replace("%29", ")");
	text.replace("%2A", "*");
	text.replace("%2a", "*");
	text.replace("%2B", "+");
	text.replace("%2b", "+");
	text.replace("%2C", ",");
	text.replace("%2c", ",");
	text.replace("%2D", "-");
	text.replace("%2d", "-");
	text.replace("%2E", ".");
	text.replace("%2e", ".");
	text.replace("%2F", "/");
	text.replace("%2f", "/");
	text.replace("%3A", ":");
	text.replace("%3a", ":");
	text.replace("%3B", ";");
	text.replace("%3b", ";");
	text.replace("%3C", "<");
	text.replace("%3c", "<");
	text.replace("%3D", "=");
	text.replace("%3d", "=");
	text.replace("%3E", ">");
	text.replace("%3e", ">");
	text.replace("%3F", "?");
	text.replace("%3f", "?");
	text.replace("%40", "@");
	text.replace("%5B", "[");
	text.replace("%5b", "[");
	text.replace("%5C", "\\");
	text.replace("%5c", "\\");
	text.replace("%5D", "]");
	text.replace("%5d", "]");
	text.replace("%7B", "{");
	text.replace("%7b", "{");
	text.replace("%7D", "}");
	text.replace("%7d", "}");
	// Decode literal percent last so double-encoded tokens like %2520 are not decoded twice.
	text.replace("%25", "%");
	return text;
}

string BuildSendHeader()
{
	string safeKey = SanitizeApiKey(api_key);
	if (safeKey.empty()) return "";

	string header = "Content-Type: application/json\r\n";
	header += "accept: application/json\r\n";
	header += "Authorization: Bearer " + safeKey + "\r\n";

	string safeReferer = SanitizeRefererHeader(AppReferer);
	if (!safeReferer.empty()) header += "HTTP-Referer: " + safeReferer + "\r\n";

	string safeTitle = SanitizeHeaderValue(AppTitle);
	if (!safeTitle.empty()) header += "X-OpenRouter-Title: " + safeTitle + "\r\n";

	return header;
}

bool IsNonVisibleContentPartType(string rawType)
{
	string typeStr = TrimWhitespace(ToAsciiLower(rawType));
	if (typeStr.empty()) return false;
	if (typeStr == "refusal" || typeStr == "summary" || typeStr == "summary_text") return true;
	if (typeStr.find("thinking") >= 0 || typeStr.find("reasoning") >= 0 || typeStr.find("thought") >= 0) return true;
	return false;
}

string extractContentPart(JsonValue part, int depth)
{
	if (depth > 4) return "";
	if (part.isString()) return part.asString();

	if (part.isArray())
	{
		string joined = "";
		for (int i = 0, len = part.size(); i < len; i++)
		{
			joined += extractContentPart(part[i], depth + 1);
		}
		return joined;
	}

	if (part.isObject())
	{
		JsonValue partType = part["type"];
		if (partType.isString() && IsNonVisibleContentPartType(partType.asString()))
		{
			return "";
		}

		JsonValue textPart = part["text"];
		if (textPart.isString())
		{
			string textStr = textPart.asString();
			if (!textStr.empty()) return textStr;
		}
		else if (textPart.isObject())
		{
			JsonValue textValue = textPart["value"];
			if (textValue.isString())
			{
				string valStr = textValue.asString();
				if (!valStr.empty()) return valStr;
			}
		}

		return extractContentPart(part["content"], depth + 1);
	}

	return "";
}

string extractContentValue(JsonValue content)
{
	return extractContentPart(content, 0);
}

string getChoiceContent(JsonValue root)
{
	if (root.isObject())
	{
		JsonValue choices = root["choices"];
		if (choices.isArray())
		{
			for (int i = 0, len = choices.size(); i < len; i++)
			{
				JsonValue choice = choices[i];
				if (!choice.isObject()) continue;

				JsonValue message = choice["message"];
				if (message.isObject())
				{
					string content = extractContentValue(message["content"]);
					if (!content.empty()) return content;
				}

				JsonValue text = choice["text"];
				if (text.isString())
				{
					string textStr = text.asString();
					if (!textStr.empty()) return textStr;
				}

				JsonValue delta = choice["delta"];
				if (delta.isObject())
				{
					string deltaContent = extractContentValue(delta["content"]);
					if (!deltaContent.empty()) return deltaContent;
				}
			}
		}
	}

	return "";
}

string getChoiceDeltaContent(JsonValue root)
{
	if (root.isObject())
	{
		JsonValue choices = root["choices"];
		if (choices.isArray())
		{
			for (int i = 0, len = choices.size(); i < len; i++)
			{
				JsonValue choice = choices[i];
				if (!choice.isObject()) continue;

				JsonValue delta = choice["delta"];
				if (delta.isObject())
				{
					string deltaContent = extractContentValue(delta["content"]);
					if (!deltaContent.empty()) return deltaContent;
				}

				JsonValue text = choice["text"];
				if (text.isString())
				{
					string textStr = text.asString();
					if (!textStr.empty()) return textStr;
				}
			}
		}
	}

	return "";
}

string getChoiceMessageContent(JsonValue root)
{
	if (root.isObject())
	{
		JsonValue choices = root["choices"];
		if (choices.isArray())
		{
			for (int i = 0, len = choices.size(); i < len; i++)
			{
				JsonValue choice = choices[i];
				if (!choice.isObject()) continue;

				JsonValue message = choice["message"];
				if (message.isObject())
				{
					string content = extractContentValue(message["content"]);
					if (!content.empty()) return content;
				}
			}
		}
	}

	return "";
}

string extractErrorObjectMessage(JsonValue errNode)
{
	if (errNode.isString())
	{
		return TrimWhitespace(errNode.asString());
	}
	if (!errNode.isObject()) return "";

	JsonValue message = errNode["message"];
	if (message.isString())
	{
		string msg = TrimWhitespace(message.asString());
		if (!msg.empty()) return msg;
	}

	JsonValue metadata = errNode["metadata"];
	if (metadata.isObject())
	{
		JsonValue raw = metadata["raw"];
		if (raw.isString())
		{
			string rawMsg = TrimWhitespace(raw.asString());
			if (!rawMsg.empty()) return rawMsg;
		}
	}

	JsonValue detail = errNode["detail"];
	if (detail.isString())
	{
		string detailMsg = TrimWhitespace(detail.asString());
		if (!detailMsg.empty()) return detailMsg;
	}

	JsonValue msgNode = errNode["msg"];
	if (msgNode.isString())
	{
		string msgStr = TrimWhitespace(msgNode.asString());
		if (!msgStr.empty()) return msgStr;
	}

	JsonValue code = errNode["code"];
	if (code.isString())
	{
		string codeStr = TrimWhitespace(code.asString());
		if (!codeStr.empty()) return "error code " + codeStr;
	}
	else if (code.isInt())
	{
		return "error code " + formatInt(code.asInt());
	}
	else if (code.isUInt())
	{
		return "error code " + formatUInt(code.asUInt());
	}
	else if (code.isInt64())
	{
		return "error code " + formatInt(code.asInt64());
	}
	else if (code.isUInt64())
	{
		return "error code " + formatUInt(code.asUInt64());
	}

	JsonValue errType = errNode["type"];
	if (errType.isString())
	{
		string typeStr = TrimWhitespace(errType.asString());
		if (!typeStr.empty()) return typeStr;
	}

	return "";
}

string getErrorMessage(JsonValue root)
{
	if (!root.isObject()) return "";

	string errMsg = extractErrorObjectMessage(root["error"]);
	if (!errMsg.empty()) return errMsg;

	JsonValue choices = root["choices"];
	bool hasChoices = choices.isArray() && choices.size() > 0;
	if (hasChoices)
	{
		for (int i = 0, len = choices.size(); i < len; i++)
		{
			JsonValue choice = choices[i];
			if (choice.isObject())
			{
				string choiceErrMsg = extractErrorObjectMessage(choice["error"]);
				if (!choiceErrMsg.empty()) return choiceErrMsg;
			}
		}
	}
	else
	{
		JsonValue topMsg = root["message"];
		if (topMsg.isString())
		{
			string msg = TrimWhitespace(topMsg.asString());
			if (!msg.empty()) return msg;
		}

		JsonValue detail = root["detail"];
		if (detail.isString())
		{
			string detailMsg = TrimWhitespace(detail.asString());
			if (!detailMsg.empty()) return detailMsg;
		}
		else if (detail.isObject())
		{
			string detailMsg = extractErrorObjectMessage(detail);
			if (!detailMsg.empty()) return detailMsg;
		}
		else if (detail.isArray())
		{
			for (int i = 0, len = detail.size(); i < len; i++)
			{
				JsonValue item = detail[i];
				string itemMsg = extractErrorObjectMessage(item);
				if (!itemMsg.empty()) return itemMsg;
			}
		}
	}

	return "";
}

int FinishReasonPriority(string reason)
{
	if (reason.empty()) return 0;
	if (reason == "error" || reason == "content_filter") return 3;
	if (reason == "length") return 2;
	return 1;
}

string getFinishReason(JsonValue root)
{
	string best = "";
	int bestPrio = 0;
	if (root.isObject())
	{
		JsonValue choices = root["choices"];
		if (choices.isArray())
		{
			for (int i = 0, len = choices.size(); i < len; i++)
			{
				JsonValue choice = choices[i];
				if (!choice.isObject()) continue;

				JsonValue finishReason = choice["finish_reason"];
				if (finishReason.isString())
				{
					string reason = TrimWhitespace(ToAsciiLower(finishReason.asString()));
					int prio = FinishReasonPriority(reason);
					if (prio > bestPrio)
					{
						best = reason;
						bestPrio = prio;
						if (bestPrio == 3) return best;
					}
				}
			}
		}
	}

	return best;
}

string BuildSystemPrompt(string langPrompt, bool retryMode, bool hasProtectedTokens)
{
	string prompt = langPrompt + " You are a professional subtitle translation engine. Translate only the visible subtitle text into the requested target language. Preserve the original meaning, tone, register, speaker personality, emotion, cultural nuance, humor, idioms, and scene context. Prefer natural, fluent target-language phrasing over literal word-for-word translation. Follow the grammar, punctuation, spacing, and writing conventions of the target language. Keep names, terms, numbers, symbols, and pre-existing non-source-language words unchanged when they should remain as-is. Preserve existing subtitle markup and control codes exactly, including HTML tags, font tags, bracketed effects, and ASS/SSA override blocks like {\\an8}; do not translate or rewrite tags and control codes. Preserve line breaks as much as possible. Never output URL-encoded tokens such as %20, %0A, %2C, %3F, or %5C; use normal spaces, punctuation, line breaks, and characters instead. Output only the translated subtitle text. Do not add explanations, comments, language labels, Markdown, wrapper quotes, or extra text. Do not censor the translation.";

	if (hasProtectedTokens)
	{
		prompt += " The source may contain placeholder tokens such as __POT_TAG_A__; copy every placeholder token exactly and do not translate, remove, split, or swap opening and closing tags.";
	}

	if (retryMode)
	{
		prompt += hasProtectedTokens
			? " Retry with stricter formatting: return only the corrected translated subtitle text, preserve all placeholders exactly, and remove any explanatory prefix, Markdown, wrapper quote, or URL-encoded token."
			: " Retry with stricter formatting: return only the corrected translated subtitle text, and remove any explanatory prefix, Markdown, wrapper quote, or URL-encoded token.";
	}

	return prompt;
}

string BuildProviderOptions()
{
	if (!DenyProviderDataCollection && !RequireZeroDataRetention) return "";

	string provider = "\"provider\": {";
	bool hasValue = false;

	if (DenyProviderDataCollection)
	{
		provider += "\"data_collection\": \"deny\"";
		hasValue = true;
	}

	if (RequireZeroDataRetention)
	{
		if (hasValue) provider += ",";
		provider += "\"zdr\": true";
	}

	provider += "},";
	return provider;
}

string BuildPostBody(string systemPrompt, string userText)
{
	string safeModel = SanitizeModelName(runtime_model, false);
	string modelStr = safeModel.empty() ? "" : "\"model\": \"" + EscapeJson(safeModel) + "\",";
	string paramsStr =
		AppendOptionalJsonNumber("temperature", RequestTemperature, "0.2", 0.0, 2.0) +
		AppendOptionalJsonPositiveInt("max_completion_tokens", RequestMaxCompletionTokens, "1024", 1, 1000000) +
		AppendOptionalJsonNumber("top_p", RequestTopP, "0.9", 0.0, 1.0, true) +
		AppendOptionalJsonNumber("frequency_penalty", RequestFrequencyPenalty, "0", -2.0, 2.0) +
		AppendOptionalJsonNumber("presence_penalty", RequestPresencePenalty, "0", -2.0, 2.0);
	return "{" + modelStr + BuildProviderOptions() + paramsStr + "\"stream\": false,\"messages\": [{ \"role\": \"system\", \"content\": \"" + EscapeJson(systemPrompt) + "\" },{ \"role\": \"user\", \"content\": \"" + EscapeJson(userText) + "\" }]}";
}

string StripUtf8Bom(string text)
{
	if (text.length() >= 3 && text.substr(0, 3) == "\xEF\xBB\xBF")
	{
		return text.substr(3);
	}
	return text;
}

bool FlushSseEvent(
	string eventType,
	string eventData,
	bool isHttpError,
	int status,
	bool &inout parsedAnyChunk,
	bool &inout sawDone,
	string &inout lastFinishReason,
	string &inout assembled,
	string &out fatalErr)
{
	fatalErr = "";
	string payload = TrimWhitespace(eventData);
	if (payload.empty()) return false;
	if (payload == "[DONE]")
	{
		sawDone = true;
		return false;
	}

	JsonReader reader;
	JsonValue chunkRoot;
	if (reader.parse(payload, chunkRoot) && chunkRoot.isObject())
	{
		parsedAnyChunk = true;

		string err = getErrorMessage(chunkRoot);
		if (!err.empty())
		{
			if (isHttpError) fatalErr = RedactSecrets("HTTP " + formatInt(status) + " API error: " + err);
			else fatalErr = RedactSecrets("API error: " + err);
			return true;
		}

		if (eventType == "error")
		{
			if (isHttpError) fatalErr = RedactSecrets("HTTP " + formatInt(status) + " API error: " + payload);
			else fatalErr = RedactSecrets("API error: " + payload);
			return true;
		}

		string finishReason = getFinishReason(chunkRoot);
		if (FinishReasonPriority(finishReason) > FinishReasonPriority(lastFinishReason))
		{
			lastFinishReason = finishReason;
		}

		string deltaContent = getChoiceDeltaContent(chunkRoot);
		if (!deltaContent.empty())
		{
			assembled += deltaContent;
		}
		else
		{
			string fullMsg = getChoiceMessageContent(chunkRoot);
			if (!fullMsg.empty()) assembled = fullMsg;
		}
		return false;
	}

	if (eventType == "error")
	{
		if (isHttpError) fatalErr = RedactSecrets("HTTP " + formatInt(status) + " API error: " + payload);
		else fatalErr = RedactSecrets("API error: " + payload);
		return true;
	}

	return false;
}

bool TryParseSseResponse(string body, bool isHttpError, int status, string &out content, string &out errOut)
{
	content = "";
	errOut = "";

	string normalized = body;
	normalized.replace("\r\n", "\n");
	normalized.replace("\r", "\n");

	string assembled = "";
	string lastFinishReason = "";
	bool parsedAnyChunk = false;
	bool sawDone = false;
	string eventType = "";
	string eventData = "";
	bool hasEventData = false;
	string fatalErr = "";
	JsonReader reader;

	int pos = 0;
	int len = normalized.length();
	while (pos < len)
	{
		int nl = normalized.find("\n", pos);
		string line = nl < 0 ? normalized.substr(pos) : normalized.substr(pos, nl - pos);
		pos = nl < 0 ? len : nl + 1;

		if (line.empty())
		{
			if (hasEventData)
			{
				if (FlushSseEvent(eventType, eventData, isHttpError, status, parsedAnyChunk, sawDone, lastFinishReason, assembled, fatalErr))
				{
					errOut = fatalErr;
					return true;
				}
				eventData = "";
				hasEventData = false;
			}
			eventType = "";
			continue;
		}

		if (line.substr(0, 1) == ":") continue;

		if (line.length() >= 6 && ToAsciiLower(line.substr(0, 6)) == "event:")
		{
			if (hasEventData)
			{
				string pending = TrimWhitespace(eventData);
				JsonValue probeRoot;
				if (eventType == "error" || pending == "[DONE]" || (reader.parse(pending, probeRoot) && probeRoot.isObject()))
				{
					if (FlushSseEvent(eventType, eventData, isHttpError, status, parsedAnyChunk, sawDone, lastFinishReason, assembled, fatalErr))
					{
						errOut = fatalErr;
						return true;
					}
					eventData = "";
					hasEventData = false;
				}
			}

			string ev = TrimWhitespace(line.substr(6));
			eventType = ToAsciiLower(ev);
			continue;
		}

		if (line.length() >= 5 && ToAsciiLower(line.substr(0, 5)) == "data:")
		{
			string piece = line.substr(5);
			if (piece.length() > 0 && piece.substr(0, 1) == " ") piece = piece.substr(1);

			if (hasEventData)
			{
				string pending = TrimWhitespace(eventData);
				JsonValue probeRoot;
				if (pending == "[DONE]" || (reader.parse(pending, probeRoot) && probeRoot.isObject()))
				{
					if (FlushSseEvent(eventType, eventData, isHttpError, status, parsedAnyChunk, sawDone, lastFinishReason, assembled, fatalErr))
					{
						errOut = fatalErr;
						return true;
					}
					eventData = "";
					hasEventData = false;
					eventType = "";
				}
			}

			if (hasEventData) eventData += "\n" + piece;
			else
			{
				eventData = piece;
				hasEventData = true;
			}
		}
	}

	if (hasEventData)
	{
		if (FlushSseEvent(eventType, eventData, isHttpError, status, parsedAnyChunk, sawDone, lastFinishReason, assembled, fatalErr))
		{
			errOut = fatalErr;
			return true;
		}
	}

	if (!parsedAnyChunk && !sawDone) return false;

	if (isHttpError)
	{
		errOut = "HTTP error status: " + formatInt(status);
		return true;
	}
	if (lastFinishReason == "error" || lastFinishReason == "content_filter")
	{
		errOut = "OpenRouter stopped the response: " + lastFinishReason;
		return true;
	}
	if (lastFinishReason == "length")
	{
		errOut = "Translation was truncated. Increase RequestMaxCompletionTokens.";
		return true;
	}

	content = assembled;
	if (content.empty()) errOut = "No translation content in response.";
	return true;
}

string SendTranslationRequest(string endpoint, string SendHeader, string systemPrompt, string userText)
{
	last_error = "";

	string validatedEndpoint = NormalizeAndValidateEndpoint(endpoint);
	if (validatedEndpoint.empty())
	{
		last_error = AllowCustomEndpointHost ? "OpenRouterEndpoint is invalid. Use an HTTPS URL without credentials, query strings, or fragments." : "OpenRouterEndpoint is invalid. Use an HTTPS openrouter.ai URL without credentials, query strings, or fragments.";
		return "";
	}

	if (SendHeader.empty())
	{
		last_error = "API key is invalid or missing. Open the extension login dialog.";
		return "";
	}

	if (EnableRequestTimeout) HostIncTimeOut(GetEffectiveRequestTimeoutMs());

	string Post = BuildPostBody(systemPrompt, userText);
	uintptr http = HostOpenHTTP(validatedEndpoint, GetEffectiveUserAgent(), SendHeader, Post, true);
	if (http == 0)
	{
		last_error = RedactSecrets("HTTP request failed: " + validatedEndpoint);
		return "";
	}

	string rawBody = HostGetContentHTTP(http);
	int status = HostGetStatusHTTP(http);
	HostCloseHTTP(http);

	if (rawBody.length() > 1048576)
	{
		last_error = "HTTP response exceeded 1 MB safety limit.";
		return "";
	}

	string json = StripUtf8Bom(rawBody);

	JsonReader Reader;
	JsonValue Root;
	string ret = "";
	bool isHttpError = status > 0 && (status < 200 || status >= 300);

	if (Reader.parse(json, Root) && Root.isObject())
	{
		string error = getErrorMessage(Root);
		string finishReason = getFinishReason(Root);
		if (!error.empty())
		{
			if (isHttpError) last_error = RedactSecrets("HTTP " + formatInt(status) + " API error: " + error);
			else last_error = RedactSecrets("API error: " + error);
		}
		else if (isHttpError)
		{
			last_error = "HTTP error status: " + formatInt(status);
		}
		else if (finishReason == "error" || finishReason == "content_filter")
		{
			last_error = "OpenRouter stopped the response: " + finishReason;
		}
		else if (finishReason == "length")
		{
			last_error = "Translation was truncated. Increase RequestMaxCompletionTokens.";
		}
		else
		{
			ret = getChoiceContent(Root);
			if (ret.empty()) last_error = "No translation content in response.";
		}
	}
	else
	{
		string sseContent = "";
		string sseError = "";
		if (TryParseSseResponse(json, isHttpError, status, sseContent, sseError))
		{
			ret = sseContent;
			last_error = sseError;
		}
		else if (isHttpError)
		{
			last_error = "HTTP error status " + formatInt(status) + " (non-JSON response).";
		}
		else
		{
			string trimmedBody = TrimWhitespace(json);
			if (trimmedBody.empty())
			{
				last_error = (status <= 0) ? "Empty HTTP response (request timed out or connection failed)." : ("Empty HTTP response (status " + formatInt(status) + ").");
			}
			else
			{
				last_error = "Could not parse JSON response.";
			}
		}
	}

	return ret;
}

string StripThinkBlocks(string text)
{
	if (text.empty()) return text;

	string lower = ToAsciiLower(text);
	int len = text.length();
	string outText = "";
	int pos = 0;
	int nextThinkOpen = -2;
	int nextThoughtOpen = -2;
	int nextThinkClose = -2;
	int nextThoughtClose = -2;

	while (pos < len)
	{
		if (nextThinkOpen != -1 && nextThinkOpen < pos) nextThinkOpen = lower.find("<think>", pos);
		if (nextThoughtOpen != -1 && nextThoughtOpen < pos) nextThoughtOpen = lower.find("<thought>", pos);

		int openIdx = -1;
		int openLen = 0;
		string openKind = "";

		if (nextThinkOpen >= 0)
		{
			openIdx = nextThinkOpen;
			openLen = 7;
			openKind = "t";
		}
		if (nextThoughtOpen >= 0 && (openIdx < 0 || nextThoughtOpen < openIdx))
		{
			openIdx = nextThoughtOpen;
			openLen = 9;
			openKind = "h";
		}

		if (openIdx < 0)
		{
			outText += text.substr(pos);
			break;
		}

		string stack = openKind;
		int scan = openIdx + openLen;
		bool closeMissing = (openKind == "t" ? (nextThinkClose == -1) : (nextThoughtClose == -1));
		if (!closeMissing)
		{
			while (!stack.empty() && scan < len)
			{
				if (nextThinkOpen != -1 && nextThinkOpen < scan) nextThinkOpen = lower.find("<think>", scan);
				if (nextThoughtOpen != -1 && nextThoughtOpen < scan) nextThoughtOpen = lower.find("<thought>", scan);
				if (nextThinkClose != -1 && nextThinkClose < scan) nextThinkClose = lower.find("</think>", scan);
				if (nextThoughtClose != -1 && nextThoughtClose < scan) nextThoughtClose = lower.find("</thought>", scan);

				int evIdx = -1;
				int evKind = 0;
				int evLen = 0;

				if (nextThinkOpen >= 0)
				{
					evIdx = nextThinkOpen;
					evKind = 1;
					evLen = 7;
				}
				if (nextThoughtOpen >= 0 && (evIdx < 0 || nextThoughtOpen < evIdx))
				{
					evIdx = nextThoughtOpen;
					evKind = 2;
					evLen = 9;
				}
				if (nextThinkClose >= 0 && (evIdx < 0 || nextThinkClose < evIdx))
				{
					evIdx = nextThinkClose;
					evKind = 3;
					evLen = 8;
				}
				if (nextThoughtClose >= 0 && (evIdx < 0 || nextThoughtClose < evIdx))
				{
					evIdx = nextThoughtClose;
					evKind = 4;
					evLen = 10;
				}

				if (evIdx < 0) break;

				if (evKind == 1)
				{
					stack += "t";
					scan = evIdx + evLen;
				}
				else if (evKind == 2)
				{
					stack += "h";
					scan = evIdx + evLen;
				}
				else
				{
					string expected = (evKind == 3) ? "t" : "h";
					string top = stack.substr(stack.length() - 1, 1);
					if (top != expected) break;
					stack = (stack.length() > 1) ? stack.substr(0, stack.length() - 1) : "";
					scan = evIdx + evLen;
				}
			}
		}

		if (stack.empty())
		{
			if (openIdx > pos) outText += text.substr(pos, openIdx - pos);
			pos = scan;
		}
		else
		{
			outText += text.substr(pos);
			break;
		}
	}

	string lower2 = ToAsciiLower(outText);
	int thinkOpen = lower2.find("<think>");
	int thoughtOpen = lower2.find("<thought>");
	int firstOpen = -1;
	if (thinkOpen >= 0) firstOpen = thinkOpen;
	if (thoughtOpen >= 0 && (firstOpen < 0 || thoughtOpen < firstOpen)) firstOpen = thoughtOpen;

	int scanLimit = (firstOpen >= 0) ? firstOpen : outText.length();
	int lastLeadingCloseEnd = 0;
	int p2 = 0;
	int nextTC = lower2.find("</think>", 0);
	int nextHC = lower2.find("</thought>", 0);
	while (p2 < scanLimit)
	{
		if (nextTC != -1 && nextTC < p2) nextTC = lower2.find("</think>", p2);
		if (nextHC != -1 && nextHC < p2) nextHC = lower2.find("</thought>", p2);

		int closeIdx = -1;
		int closeLen = 0;
		if (nextTC >= 0 && nextTC < scanLimit)
		{
			closeIdx = nextTC;
			closeLen = 8;
		}
		if (nextHC >= 0 && nextHC < scanLimit && (closeIdx < 0 || nextHC < closeIdx))
		{
			closeIdx = nextHC;
			closeLen = 10;
		}
		if (closeIdx < 0) break;

		lastLeadingCloseEnd = closeIdx + closeLen;
		p2 = lastLeadingCloseEnd;
	}

	if (lastLeadingCloseEnd > 0)
	{
		return lastLeadingCloseEnd < outText.length() ? outText.substr(lastLeadingCloseEnd) : "";
	}
	return outText;
}

bool HasUnclosedThinkBlock(string text)
{
	string lower = ToAsciiLower(text);
	return lower.find("<think>") >= 0 || lower.find("</think>") >= 0 || lower.find("<thought>") >= 0 || lower.find("</thought>") >= 0;
}

bool IsHexDigit(string ch)
{
	if (ch.length() != 1) return false;
	string hex = "0123456789abcdefABCDEF";
	return hex.find(ch) >= 0;
}

bool IsHttpUrlStartBoundary(string lower, int urlStart)
{
	if (urlStart <= 0) return true;
	string prev = lower.substr(urlStart - 1, 1);
	if (!IsAsciiAlphaNum(prev)) return true;
	if (urlStart >= 3 && lower.substr(urlStart - 3, 1) == "%")
	{
		string esc = lower.substr(urlStart - 3, 3);
		if (esc == "%20" || esc == "%09" || esc == "%0a" || esc == "%0d" ||
			esc == "%22" || esc == "%27" || esc == "%28" || esc == "%29" ||
			esc == "%3a" || esc == "%3c" || esc == "%3d" || esc == "%3e" ||
			esc == "%5b" || esc == "%5d" || esc == "%2c" || esc == "%3b")
		{
			return true;
		}
	}
	return false;
}

int FindNextHttpUrlStart(string lower, int pos)
{
	int len = lower.length();
	int searchPos = pos;
	while (searchPos < len)
	{
		int httpIdx = lower.find("http://", searchPos);
		int httpsIdx = lower.find("https://", searchPos);
		int urlStart = -1;
		if (httpIdx >= 0) urlStart = httpIdx;
		if (httpsIdx >= 0 && (urlStart < 0 || httpsIdx < urlStart)) urlStart = httpsIdx;
		if (urlStart < 0) return -1;
		if (IsHttpUrlStartBoundary(lower, urlStart)) return urlStart;
		searchPos = urlStart + 1;
	}
	return -1;
}

bool IsEncodedThinkTagAt(string lower, int pos)
{
	int len = lower.length();
	if (pos + 11 > len || lower.substr(pos, 3) != "%3c") return false;
	if (pos + 11 <= len && lower.substr(pos, 11) == "%3cthink%3e") return true;
	if (pos + 12 <= len && lower.substr(pos, 12) == "%3c/think%3e") return true;
	if (pos + 14 <= len && lower.substr(pos, 14) == "%3c%2fthink%3e") return true;
	if (pos + 13 <= len && lower.substr(pos, 13) == "%3cthought%3e") return true;
	if (pos + 14 <= len && lower.substr(pos, 14) == "%3c/thought%3e") return true;
	if (pos + 16 <= len && lower.substr(pos, 16) == "%3c%2fthought%3e") return true;
	return false;
}

int FindHttpUrlEnd(string text, string lower, int urlStart)
{
	int len = text.length();
	int schemeEnd = urlStart;
	if (urlStart + 8 <= len && lower.substr(urlStart, 8) == "https://") schemeEnd = urlStart + 8;
	else if (urlStart + 7 <= len && lower.substr(urlStart, 7) == "http://") schemeEnd = urlStart + 7;

	bool hasPathOrQuery = false;
	int urlEnd = urlStart;
	while (urlEnd < len)
	{
		string ch = text.substr(urlEnd, 1);
		if (IsAsciiWhitespace(ch) || ch == ")" || ch == "]" || ch == ">" || ch == "<" || ch == "\"" || ch == "'") break;
		if (urlEnd >= schemeEnd && (ch == "/" || ch == "?")) hasPathOrQuery = true;
		if (ch == "%" && urlEnd + 3 <= len)
		{
			string esc = lower.substr(urlEnd, 3);
			if (esc == "%0a" || esc == "%0d")
			{
				break;
			}
			if ((esc == "%22" || esc == "%27") && (!hasPathOrQuery || (urlStart >= 3 && lower.substr(urlStart - 3, 3) == esc)))
			{
				break;
			}
			if (esc == "%29" || esc == "%5d")
			{
				if (!hasPathOrQuery) break;
				int unclosed = 0;
				string openCh = (esc == "%29") ? "(" : "[";
				string closeCh = (esc == "%29") ? ")" : "]";
				string openEsc = (esc == "%29") ? "%28" : "%5b";
				string closeEsc = esc;
				for (int i = 0; i < urlStart; i++)
				{
					string pch = text.substr(i, 1);
					if (pch == openCh) unclosed++;
					else if (pch == closeCh && unclosed > 0) unclosed--;
					else if (pch == "%" && i + 3 <= urlStart)
					{
						string pesc = lower.substr(i, 3);
						if (pesc == openEsc) { unclosed++; i += 2; }
						else if (pesc == closeEsc) { if (unclosed > 0) unclosed--; i += 2; }
					}
				}
				if (unclosed > 0) break;
			}
			if ((esc == "%3c" || esc == "%3e") && !hasPathOrQuery)
			{
				break;
			}
			if (esc == "%3c" && IsEncodedThinkTagAt(lower, urlEnd))
			{
				break;
			}
			if (esc == "%20" && urlEnd >= schemeEnd && !hasPathOrQuery)
			{
				break;
			}
		}
		urlEnd++;
	}
	return urlEnd;
}

string StripHttpUrls(string text)
{
	string lower = ToAsciiLower(text);
	string ret = "";
	int pos = 0;
	int len = text.length();

	while (pos < len)
	{
		int urlStart = FindNextHttpUrlStart(lower, pos);
		if (urlStart < 0)
		{
			ret += text.substr(pos);
			break;
		}

		ret += text.substr(pos, urlStart - pos);
		int urlEnd = FindHttpUrlEnd(text, lower, urlStart);
		ret += " ";
		pos = urlEnd;
	}

	return ret;
}

string DecodeCommonUrlEscapesOutsideUrls(string text)
{
	string lower = ToAsciiLower(text);
	string ret = "";
	int pos = 0;
	int len = text.length();

	while (pos < len)
	{
		int urlStart = FindNextHttpUrlStart(lower, pos);
		if (urlStart < 0)
		{
			ret += DecodeCommonUrlEscapes(text.substr(pos));
			break;
		}

		if (urlStart > pos)
		{
			ret += DecodeCommonUrlEscapes(text.substr(pos, urlStart - pos));
		}

		int urlEnd = FindHttpUrlEnd(text, lower, urlStart);
		ret += text.substr(urlStart, urlEnd - urlStart);
		pos = urlEnd;
	}

	return ret;
}

int CountSubstr(string haystack, string needle)
{
	if (haystack.empty() || needle.empty()) return 0;
	int count = 0;
	int pos = 0;
	int needleLen = needle.length();
	while (pos < haystack.length())
	{
		int idx = haystack.find(needle, pos);
		if (idx < 0) break;
		count++;
		pos = idx + needleLen;
	}
	return count;
}

string MaskProtectionTokensWithSpaces(string text)
{
	string lowerText = ToAsciiLower(text);
	if (lowerText.find("__pot_tag_") < 0) return text;

	string ret = "";
	int pos = 0;
	int len = text.length();
	int lowerLen = lowerText.length();
	while (pos < len)
	{
		int found = lowerText.find("__pot_tag_", pos);
		if (found < 0)
		{
			ret += text.substr(pos);
			break;
		}

		int endIdx = found + 10;
		while (endIdx < lowerLen && IsAsciiAlphaNum(lowerText.substr(endIdx, 1))) endIdx++;

		if (endIdx > found + 10 && endIdx + 2 <= lowerLen && lowerText.substr(endIdx, 2) == "__")
		{
			ret += text.substr(pos, found - pos);
			ret += " ";
			bool nextValidTokenAtEnd = false;
			if (endIdx + 10 < lowerLen && lowerText.substr(endIdx, 10) == "__pot_tag_")
			{
				int nextEnd = endIdx + 10;
				while (nextEnd < lowerLen && IsAsciiAlphaNum(lowerText.substr(nextEnd, 1))) nextEnd++;
				if (nextEnd > endIdx + 10 && nextEnd + 2 <= lowerLen && lowerText.substr(nextEnd, 2) == "__")
				{
					nextValidTokenAtEnd = true;
				}
			}
			pos = nextValidTokenAtEnd ? endIdx : endIdx + 2;
		}
		else
		{
			ret += text.substr(pos, found + 9 - pos);
			pos = found + 9;
		}
	}
	return ret;
}

bool IsUrlEncodedLeftWordOrEscapeNeighbor(string textLower, int pos)
{
	if (pos < 0 || pos >= textLower.length()) return false;
	string ch = textLower.substr(pos, 1);
	if (IsAsciiAlphaNum(ch)) return true;
	if (!IsAllAsciiPrintable(ch) && !IsControlChar(ch))
	{
		if (pos >= 2 && textLower.substr(pos - 2, 2) == "\xE2\x80") return false;
		if (pos >= 1 && textLower.substr(pos - 1, 1) == "\xC2") return false;
		return true;
	}

	if (pos >= 2 && textLower.substr(pos - 2, 1) == "%" && IsHexDigit(textLower.substr(pos - 1, 1)) && IsHexDigit(ch))
	{
		return true;
	}

	return false;
}

bool IsUrlEncodedRightWordChar(string textLower, int pos)
{
	if (pos < 0 || pos >= textLower.length()) return false;
	string ch = textLower.substr(pos, 1);
	string letters = "abcdefghijklmnopqrstuvwxyz";
	if (letters.find(ch) >= 0) return true;
	if (!IsAllAsciiPrintable(ch) && !IsControlChar(ch))
	{
		if (pos + 2 < textLower.length() && textLower.substr(pos, 2) == "\xE2\x80") return false;
		if (pos + 1 < textLower.length() && ch == "\xC2") return false;
		return true;
	}
	return false;
}

int SkipProtectionTokenBackward(string textLower, int pos)
{
	if (pos < 12) return pos;
	if (textLower.substr(pos - 1, 2) != "__") return pos;
	int cur = pos - 2;
	int alnumCount = 0;
	while (cur >= 0 && IsAsciiAlphaNum(textLower.substr(cur, 1)))
	{
		alnumCount++;
		cur--;
	}
	if (alnumCount > 0 && cur >= 9 && textLower.substr(cur - 9, 10) == "__pot_tag_")
	{
		return cur - 10;
	}
	return pos;
}

int SkipProtectionTokenForward(string textLower, int pos)
{
	int len = textLower.length();
	if (pos < 0 || pos + 13 > len) return pos;
	if (textLower.substr(pos, 10) != "__pot_tag_") return pos;
	int cur = pos + 10;
	int alnumCount = 0;
	while (cur < len && IsAsciiAlphaNum(textLower.substr(cur, 1)))
	{
		alnumCount++;
		cur++;
	}
	if (alnumCount > 0 && cur + 2 <= len && textLower.substr(cur, 2) == "__")
	{
		return cur + 2;
	}
	return pos;
}

int CountBridgedPercent20(string rawLower)
{
	int count = 0;
	int pos = 0;
	int len = rawLower.length();
	string bridgePunct = ".,!?)]";
	while (pos < len)
	{
		int idx = rawLower.find("%20", pos);
		if (idx < 0) break;
		int rightPos = idx + 3;
		int rightSkipped = SkipProtectionTokenForward(rawLower, rightPos);
		while (rightSkipped > rightPos)
		{
			rightPos = rightSkipped;
			rightSkipped = SkipProtectionTokenForward(rawLower, rightPos);
		}
		bool rightIsWord = IsUrlEncodedRightWordChar(rawLower, rightPos);
		bool rightIsDigit = rightPos < len && DigitValue(rawLower.substr(rightPos, 1)) >= 0;
		if (idx > 0 && (rightIsWord || rightIsDigit))
		{
			int leftPos = idx - 1;
			int skipped = SkipProtectionTokenBackward(rawLower, leftPos);
			while (skipped < leftPos)
			{
				leftPos = skipped;
				skipped = SkipProtectionTokenBackward(rawLower, leftPos);
			}
			if (leftPos < idx - 1)
			{
				if (leftPos >= 0)
				{
					if (rightIsWord && IsUrlEncodedLeftWordOrEscapeNeighbor(rawLower, leftPos))
					{
						count++;
					}
					else if (leftPos > 0 && bridgePunct.find(rawLower.substr(leftPos, 1)) >= 0 && IsUrlEncodedLeftWordOrEscapeNeighbor(rawLower, leftPos - 1))
					{
						count++;
					}
				}
			}
			else if (leftPos > 0 && bridgePunct.find(rawLower.substr(leftPos, 1)) >= 0 && IsUrlEncodedLeftWordOrEscapeNeighbor(rawLower, leftPos - 1))
			{
				count++;
			}
		}
		pos = idx + 3;
	}
	return count;
}

int CountStandalonePercent20(string textLower)
{
	int count = 0;
	int pos = 0;
	int len = textLower.length();
	while (pos < len)
	{
		int idx = textLower.find("%20", pos);
		if (idx < 0) break;
		bool leftAdj = idx > 0 && IsUrlEncodedLeftWordOrEscapeNeighbor(textLower, idx - 1);
		bool followedByDigit = idx + 3 < len && DigitValue(textLower.substr(idx + 3, 1)) >= 0;
		if (leftAdj || !followedByDigit)
		{
			count++;
		}
		pos = idx + 3;
	}
	return count;
}

int CountLeftAdjacentPercent20(string textLower)
{
	int count = 0;
	int pos = 0;
	int len = textLower.length();
	while (pos < len)
	{
		int idx = textLower.find("%20", pos);
		if (idx < 0) break;
		if (idx > 0 && IsUrlEncodedLeftWordOrEscapeNeighbor(textLower, idx - 1))
		{
			count++;
		}
		pos = idx + 3;
	}
	return count;
}

int CountRightLetterAdjacentPercent20(string textLower)
{
	int count = 0;
	int pos = 0;
	int len = textLower.length();
	while (pos < len)
	{
		int idx = textLower.find("%20", pos);
		if (idx < 0) break;
		if (idx + 3 < len && IsUrlEncodedRightWordChar(textLower, idx + 3))
		{
			count++;
		}
		pos = idx + 3;
	}
	return count;
}

int CountLeftAdjacentEscape(string textLower, string needle)
{
	if (textLower.empty() || needle.empty()) return 0;
	int count = 0;
	int pos = 0;
	int len = textLower.length();
	int needleLen = needle.length();
	while (pos < len)
	{
		int idx = textLower.find(needle, pos);
		if (idx < 0) break;
		if (idx > 0 && IsUrlEncodedLeftWordOrEscapeNeighbor(textLower, idx - 1))
		{
			count++;
		}
		pos = idx + needleLen;
	}
	return count;
}

bool HasNewUtf8PercentSequence(string textLower, string origLower)
{
	string highChars = "89abcdef";
	string hexLetters = "abcdef";
	int len = textLower.length();
	for (int i = 0; i + 2 < len; i++)
	{
		if (textLower.substr(i, 1) != "%") continue;
		string h1 = textLower.substr(i + 1, 1);
		string h2 = textLower.substr(i + 2, 1);
		if (highChars.find(h1) < 0 || !IsHexDigit(h2)) continue;
		if (hexLetters.find(h1) < 0 && hexLetters.find(h2) < 0) continue;

		string seq3 = textLower.substr(i, 3);
		if (origLower.find(seq3) < 0) return true;
	}
	return false;
}

bool IsLikelyUrlEncodedOutput(string text, string originalText)
{
	if (text.empty() || text.find("%") < 0) return false;

	string noHttpText = StripHttpUrls(text);
	if (noHttpText.find("%") < 0) return false;
	string noHttpOrig = StripHttpUrls(originalText);

	string cleanText = MaskProtectionTokensWithSpaces(noHttpText);
	if (cleanText.find("%") < 0) return false;
	string cleanOrig = MaskProtectionTokensWithSpaces(noHttpOrig);

	string textLower = ToAsciiLower(cleanText);
	string origLower = ToAsciiLower(cleanOrig);

	if (CountSubstr(textLower, "%0a") > CountSubstr(origLower, "%0a")) return true;
	if (CountSubstr(textLower, "%0d") > CountSubstr(origLower, "%0d")) return true;

	int newLeftAdjSpace = CountLeftAdjacentPercent20(textLower) - CountLeftAdjacentPercent20(origLower);
	if (newLeftAdjSpace > 0) return true;

	int newRightAdjSpace = CountRightLetterAdjacentPercent20(textLower) - CountRightLetterAdjacentPercent20(origLower);
	if (newRightAdjSpace > 0) return true;

	int newBridgedSpace = CountBridgedPercent20(ToAsciiLower(noHttpText)) - CountBridgedPercent20(ToAsciiLower(noHttpOrig));
	if (newBridgedSpace > 0) return true;

	bool hasNoSpace = noHttpText.find(" ") < 0;

	int newSpace = CountStandalonePercent20(textLower) - CountStandalonePercent20(origLower);

	int newCommonOther = 0;
	int d1 = CountSubstr(textLower, "%2c") - CountSubstr(origLower, "%2c");
	if (d1 > 0) newCommonOther += d1;
	int d2 = CountSubstr(textLower, "%3f") - CountSubstr(origLower, "%3f");
	if (d2 > 0) newCommonOther += d2;
	int d3 = CountLeftAdjacentEscape(textLower, "%21") - CountLeftAdjacentEscape(origLower, "%21");
	if (d3 > 0) newCommonOther += d3;
	int d4 = CountSubstr(textLower, "%2e") - CountSubstr(origLower, "%2e");
	if (d4 > 0) newCommonOther += d4;
	int d5 = CountSubstr(textLower, "%3a") - CountSubstr(origLower, "%3a");
	if (d5 > 0) newCommonOther += d5;
	int d6 = CountSubstr(textLower, "%5c") - CountSubstr(origLower, "%5c");
	if (d6 > 0) newCommonOther += d6;
	int d7 = CountLeftAdjacentEscape(textLower, "%27") - CountLeftAdjacentEscape(origLower, "%27");
	if (d7 > 0) newCommonOther += d7;
	int d8 = CountSubstr(textLower, "%3c") - CountSubstr(origLower, "%3c");
	if (d8 > 0) newCommonOther += d8;
	int d9 = CountSubstr(textLower, "%3e") - CountSubstr(origLower, "%3e");
	if (d9 > 0) newCommonOther += d9;

	if (d8 > 0 && d9 > 0) return true;
	if (newSpace >= 1 && newCommonOther >= 1) return true;
	if (hasNoSpace && newCommonOther >= 2) return true;

	return false;
}

bool IsEnglishColonSafeguard(string dstLang, string originalText)
{
	string lowerDst = TrimWhitespace(ToAsciiLower(dstLang));
	if (lowerDst != "english") return false;
	return originalText.find(":") >= 0 || originalText.find("\xEF\xBC\x9A") >= 0;
}

int FindHereIsWrapperEnd(string text, string dstLang, string originalText)
{
	string lower = ToAsciiLower(text);

	int prefixLen = 0;
	if (lower.find("here is ") == 0) prefixLen = 8;
	else if (lower.find("here's ") == 0) prefixLen = 7;
	else return -1;

	int colonPos = lower.find(":", prefixLen);
	if (colonPos < 0) return -1;

	int nlPos = lower.find("\n", prefixLen);
	if (nlPos >= 0 && nlPos < colonPos) return -1;
	int crPos = lower.find("\r", prefixLen);
	if (crPos >= 0 && crPos < colonPos) return -1;

	if (colonPos - prefixLen > 80) return -1;

	string allowedChars = "abcdefghijklmnopqrstuvwxyz ,-'";
	string header = lower.substr(prefixLen, colonPos - prefixLen);
	for (int i = 0, len = header.length(); i < len; i++)
	{
		if (allowedChars.find(header.substr(i, 1)) < 0) return -1;
	}

	header = TrimWhitespace(header);
	bool suppressOutput = IsEnglishColonSafeguard(dstLang, originalText);
	bool hasWrapperWord =
		header.find("translat") >= 0 ||
		header.find("subtitle") >= 0 ||
		header.find("caption") >= 0 ||
		(!suppressOutput && header.find("output") >= 0);

	if (!hasWrapperWord && !suppressOutput && !dstLang.empty())
	{
		string lowerDst = TrimWhitespace(ToAsciiLower(dstLang));
		if (!lowerDst.empty() && (header == lowerDst || header == "the " + lowerDst || header == "your " + lowerDst))
		{
			hasWrapperWord = true;
		}
	}

	if (!hasWrapperWord) return -1;
	return colonPos + 1;
}

bool IsAllowedCodeFenceLanguage(string info, string dstLang)
{
	string tag = TrimWhitespace(ToAsciiLower(info));
	if (tag.empty()) return true;

	if (tag == "text" || tag == "txt" || tag == "plain" || tag == "plaintext" ||
		tag == "markdown" || tag == "md" || tag == "srt" || tag == "ass" ||
		tag == "ssa" || tag == "vtt" || tag == "webvtt" || tag == "sub" ||
		tag == "subtitle" || tag == "subtitles" || tag == "translation" ||
		tag == "translated" || tag == "output")
	{
		return true;
	}

	if (tag == "ko" || tag == "en" || tag == "ja" || tag == "zh" ||
		tag == "zh-cn" || tag == "zh-tw" || tag == "es" || tag == "fr" ||
		tag == "de" || tag == "it" || tag == "pt" || tag == "pt-br" ||
		tag == "ru" || tag == "ar" || tag == "tr" || tag == "vi" ||
		tag == "th" || tag == "id" || tag == "pl" || tag == "nl" ||
		tag == "uk" || tag == "hi" || tag == "sv" || tag == "cs" ||
		tag == "da" || tag == "fi" || tag == "el" || tag == "he" ||
		tag == "hu" || tag == "no" || tag == "nb" || tag == "ro" ||
		tag == "fa" || tag == "bg" || tag == "hr" || tag == "sk" ||
		tag == "sl" || tag == "sr" || tag == "ca" || tag == "et" ||
		tag == "lv" || tag == "lt" || tag == "is" || tag == "ga" ||
		tag == "cy" || tag == "ms" || tag == "bn" || tag == "ta" ||
		tag == "ur")
	{
		return true;
	}

	string lowerDst = TrimWhitespace(ToAsciiLower(dstLang));
	if (!lowerDst.empty() && tag == lowerDst) return true;
	return false;
}

string StripMarkdownCodeFence(string text, string dstLang = "")
{
	string s = TrimWhitespace(text);
	int len = s.length();
	if (len < 6) return text;

	int fenceLen = 0;
	while (fenceLen < len && s.substr(fenceLen, 1) == "`") fenceLen++;
	if (fenceLen < 3 || len < fenceLen * 2) return text;

	string fence = s.substr(0, fenceLen);
	int firstNl = s.find("\n");
	if (firstNl >= fenceLen)
	{
		string openInfo = s.substr(fenceLen, firstNl - fenceLen);
		if (openInfo.find("`") >= 0) return text;
		if (!IsAllowedCodeFenceLanguage(openInfo, dstLang)) return text;

		int lastNl = firstNl;
		int nlSearch = firstNl + 1;
		while (nlSearch < len)
		{
			int nextNl = s.find("\n", nlSearch);
			if (nextNl < 0) break;
			lastNl = nextNl;
			nlSearch = nextNl + 1;
		}
		if (lastNl <= firstNl) return text;

		string closingLine = TrimWhitespace(s.substr(lastNl + 1));
		if (closingLine != fence) return text;

		string inner = s.substr(firstNl + 1, lastNl - firstNl - 1);
		if (inner.find(fence) >= 0) return text;
		return TrimWhitespace(inner);
	}

	if (firstNl < 0 && len > fenceLen * 2 && s.substr(len - fenceLen, fenceLen) == fence && s.substr(len - fenceLen - 1, 1) != "`")
	{
		string inner = s.substr(fenceLen, len - fenceLen * 2);
		if (inner.find(fence) >= 0) return text;
		return TrimWhitespace(inner);
	}

	return text;
}

string StripInstructionalPrefix(string text, string dstLang, string originalText)
{
	string s = TrimWhitespace(text);
	if (s.empty()) return s;

	int wrapperEnd = FindHereIsWrapperEnd(s, dstLang, originalText);
	if (wrapperEnd > 0)
	{
		s = TrimWhitespace(wrapperEnd < s.length() ? s.substr(wrapperEnd) : "");
		return s;
	}

	string lower = ToAsciiLower(s);
	bool suppressColonLabels = IsEnglishColonSafeguard(dstLang, originalText);

	int stripLen = 0;
	if (!suppressColonLabels && lower.find("translated subtitle:") == 0) stripLen = 20;
	else if (!suppressColonLabels && lower.find("translated text:") == 0) stripLen = 16;
	else if (!suppressColonLabels && lower.find("translation:") == 0) stripLen = 12;
	else if (!suppressColonLabels && lower.find("output:") == 0) stripLen = 7;

	if (stripLen > 0)
	{
		s = TrimWhitespace(stripLen < s.length() ? s.substr(stripLen) : "");
	}

	return s;
}

string CleanTranslatedText(string ret, string dstLang = "", string originalText = "")
{
	ret = StripThinkBlocks(ret);
	if (IsLikelyUrlEncodedOutput(ret, originalText))
	{
		ret = DecodeCommonUrlEscapesOutsideUrls(ret);
		ret = StripThinkBlocks(ret);
	}
	ret = ReplaceAllCaseInsensitive(ret, "<br>", "\n");
	ret = ReplaceAllCaseInsensitive(ret, "<br/>", "\n");
	ret = ReplaceAllCaseInsensitive(ret, "<br />", "\n");
	ret = ReplaceAllCaseInsensitive(ret, "<br  />", "\n");
	ret.replace("\r\n", "\n");
	ret.replace("\r", "\n");
	ret = TrimWhitespace(ret);

	for (int iter = 0; iter < 4; iter++)
	{
		string prev = ret;
		ret = StripMarkdownCodeFence(ret, dstLang);
		ret = StripInstructionalPrefix(ret, dstLang, originalText);
		ret = StripMarkdownCodeFence(ret, dstLang);
		if (ret == prev) break;
	}

	while (ret.find("\n\n") >= 0) ret.replace("\n\n", "\n");
	ret = TrimWhitespace(ret);
	return ret;
}

bool ContainsUrlEncodedToken(string text, string originalText = "")
{
	if (IsLikelyUrlEncodedOutput(text, originalText)) return true;

	string cleanText = StripHttpUrls(text);
	if (cleanText.find("%") < 0) return false;
	string cleanOrig = StripHttpUrls(originalText);
	if (HasNewUtf8PercentSequence(ToAsciiLower(cleanText), ToAsciiLower(cleanOrig))) return true;

	return false;
}

bool HasInstructionalWrapper(string text, string dstLang = "", string originalText = "")
{
	string probe = TrimWhitespace(text);
	if (HasUnclosedThinkBlock(probe)) return true;

	string lower = ToAsciiLower(probe);
	bool suppressColonLabels = IsEnglishColonSafeguard(dstLang, originalText);

	if (FindHereIsWrapperEnd(probe, dstLang, originalText) > 0) return true;
	if (!suppressColonLabels && (lower.find("translated text:") == 0 || lower.find("translated subtitle:") == 0)) return true;
	if (!suppressColonLabels && (lower.find("translation:") == 0 || lower.find("output:") == 0)) return true;
	if (probe.find("```") >= 0) return true;
	return false;
}

bool IsInvalidCleanedOutput(string cleaned, array<string> &in protectedParts, array<string> &in protectedTokens, string originalText, string dstLang, string visibleOriginalText = "")
{
	string visOrig = visibleOriginalText.empty() ? originalText : visibleOriginalText;
	if (cleaned.empty()) return true;
	if (!HasTranslatableText(cleaned, protectedTokens)) return true;
	if (HasInstructionalWrapper(cleaned, dstLang, visOrig)) return true;
	if (ContainsUrlEncodedToken(cleaned, visOrig)) return true;
	if (HasInvalidProtectedTokens(cleaned, protectedParts, protectedTokens, originalText)) return true;
	return false;
}

bool NeedsQualityRetry(string raw, string cleaned, array<string> &in protectedParts, array<string> &in protectedTokens, string originalText, string dstLang, string visibleOriginalText = "")
{
	if (!EnableQualityRetry) return false;
	if (raw.empty()) return false;
	string visOrig = visibleOriginalText.empty() ? originalText : visibleOriginalText;
	if (IsInvalidCleanedOutput(cleaned, protectedParts, protectedTokens, originalText, dstLang, visOrig)) return true;

	string rawVisible = StripThinkBlocks(raw);
	if (IsLikelyUrlEncodedOutput(rawVisible, visOrig)) return true;

	return false;
}

string Translate(string Text, string &in SrcLang, string &in DstLang)
{
	if (DebugMode) HostOpenConsole();
	if (api_key.empty())
	{
		string dbg = DebugReturn("API key is missing. Open the extension login dialog.");
		if (!dbg.empty())
		{
			SrcLang = "UTF8";
			DstLang = "UTF8";
		}
		return dbg;
	}

	string endpoint = NormalizeAndValidateEndpoint(OpenRouterEndpoint);
	if (endpoint.empty())
	{
		string dbg = DebugReturn(AllowCustomEndpointHost ? "OpenRouterEndpoint is invalid. Use an HTTPS URL without credentials, query strings, or fragments." : "OpenRouterEndpoint is invalid. Use an HTTPS openrouter.ai URL without credentials, query strings, or fragments.");
		if (!dbg.empty())
		{
			SrcLang = "UTF8";
			DstLang = "UTF8";
		}
		return dbg;
	}

	string SendHeader = BuildSendHeader();
	if (SendHeader.empty())
	{
		string dbg = DebugReturn("API key is invalid. Re-enter a valid key without spaces or control characters.");
		if (!dbg.empty())
		{
			SrcLang = "UTF8";
			DstLang = "UTF8";
		}
		return dbg;
	}

	string trimmedInput = TrimWhitespace(Text);
	if (trimmedInput.empty()) return "";

	string safeSrcLang = SanitizeLangName(SrcLang);
	string safeDstLang = SanitizeLangName(DstLang);
	if (safeDstLang.empty())
	{
		string dbg = DebugReturn("Target language is missing.");
		if (!dbg.empty())
		{
			SrcLang = "UTF8";
			DstLang = "UTF8";
		}
		return dbg;
	}

	string cacheKey = BuildCacheKey(endpoint, Text, safeSrcLang, safeDstLang);
	string cached = GetCachedTranslation(cacheKey);
	if (!cached.empty())
	{
		SrcLang = "UTF8";
		DstLang = "UTF8";
		return cached;
	}

	array<string> protectedParts;
	array<string> protectedTokens;
	bool protectionOverflow = false;
	string requestText = ProtectMarkup(Text, protectedParts, protectedTokens, protectionOverflow);
	if (protectionOverflow)
	{
		string dbg = DebugReturn("Subtitle contains too many markup fragments to protect safely.");
		if (!dbg.empty())
		{
			SrcLang = "UTF8";
			DstLang = "UTF8";
		}
		return dbg;
	}
	if (!HasTranslatableText(requestText, protectedTokens))
	{
		SrcLang = "UTF8";
		DstLang = "UTF8";
		return Text;
	}

	bool hasProtectedTokens = protectedTokens.size() > 0;
	string langPrompt = (safeSrcLang.empty() ? "Translate the subtitle" : "Translate from " + safeSrcLang) + " to " + safeDstLang + ".";
	string raw = SendTranslationRequest(endpoint, SendHeader, BuildSystemPrompt(langPrompt, false, hasProtectedTokens), requestText);
	string ret = raw.empty() ? "" : CleanTranslatedText(raw, safeDstLang, requestText);

	if (NeedsQualityRetry(raw, ret, protectedParts, protectedTokens, Text, safeDstLang, requestText))
	{
		int maxRetries = GetEffectiveMaxQualityRetries();
		for (int i = 0; i < maxRetries; i++)
		{
			string retryRaw = SendTranslationRequest(endpoint, SendHeader, BuildSystemPrompt(langPrompt, true, hasProtectedTokens), requestText);
			string retryRet = retryRaw.empty() ? "" : CleanTranslatedText(retryRaw, safeDstLang, requestText);

			if (!retryRet.empty())
			{
				bool curInvalid = IsInvalidCleanedOutput(ret, protectedParts, protectedTokens, Text, safeDstLang, requestText);
				bool retryInvalid = IsInvalidCleanedOutput(retryRet, protectedParts, protectedTokens, Text, safeDstLang, requestText);
				bool retryNeedsMore = NeedsQualityRetry(retryRaw, retryRet, protectedParts, protectedTokens, Text, safeDstLang, requestText);
				if (curInvalid ? (!retryInvalid || ret.empty()) : (!retryInvalid && !retryNeedsMore))
				{
					raw = retryRaw;
					ret = retryRet;
					if (!retryNeedsMore) break;
				}
			}
		}
	}

	if (!ret.empty() && IsInvalidCleanedOutput(ret, protectedParts, protectedTokens, Text, safeDstLang, requestText))
	{
		last_error = "Model output failed subtitle format validation.";
		ret = "";
	}

	if (ret.empty())
	{
		if (last_error.empty()) last_error = "Model returned an empty translation.";
		ret = DebugReturn(last_error);
		if (!ret.empty())
		{
			SrcLang = "UTF8";
			DstLang = "UTF8";
		}
	}
	else
	{
		ret = RestoreMarkup(ret, protectedParts, protectedTokens);
		SrcLang = "UTF8";
		DstLang = "UTF8";
		PutCachedTranslation(cacheKey, ret);
	}

	return ret;
}
