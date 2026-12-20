module json_test;

import json;
import util;
import harness;

private bool parseOk(string src)
{
    JVal v;
    return jsonParse(src.ptr, src.length, &v);
}

private bool parseStrictOk(string src)
{
    JVal v;
    return jsonParseStrict(src.ptr, src.length, &v);
}

private bool parseNum(string src, double expect)
{
    JVal v;
    if (!jsonParse(src.ptr, src.length, &v))
        return false;
    return v.kind == JKind.jnum && v.num == expect;
}

private double nanValue()
{
    ulong bits = 0x7FF8000000000000UL;
    return *cast(double*)&bits;
}

private string nestedArrayDoc(size_t depth)
{
    Str s;
    for (size_t i = 0; i < depth; ++i)
        s.addc('[');
    s.add("1");
    for (size_t i = 0; i < depth; ++i)
        s.addc(']');
    return s.str();
}

private string nestedObjectDoc(size_t depth)
{
    Str s;
    for (size_t i = 0; i < depth; ++i)
        s.add("{\"k\":");
    s.add("1");
    for (size_t i = 0; i < depth; ++i)
        s.addc('}');
    return s.str();
}

private string alternatingDoc(size_t depth)
{
    Str s;
    for (size_t i = 0; i < depth; ++i)
    {
        if (i % 2 == 0)
            s.add("[");
        else
            s.add("{\"k\":");
    }
    s.add("1");
    for (size_t i = depth; i > 0; --i)
    {
        if ((i - 1) % 2 == 0)
            s.addc(']');
        else
            s.addc('}');
    }
    return s.str();
}

private string nestedEmptyArrayDoc(size_t depth)
{
    Str s;
    for (size_t i = 0; i < depth; ++i)
        s.addc('[');
    for (size_t i = 0; i < depth; ++i)
        s.addc(']');
    return s.str();
}

private string nestedEmptyObjectDoc(size_t depth)
{
    Str s;
    for (size_t i = 0; i + 1 < depth; ++i)
        s.add("{\"k\":");
    s.add("{}");
    for (size_t i = 0; i + 1 < depth; ++i)
        s.addc('}');
    return s.str();
}

private string unfinishedSiblingDoc(size_t depth)
{
    Str s;
    s.add("{\"sibling\":\"paint\",\"deep\":");
    for (size_t i = 0; i < depth; ++i)
        s.addc('[');
    s.add("1");
    return s.str();
}

private void checkValueRejected(string label, string text)
{
    JVal v = jStrLit(text);
    Str written;
    check(label, !jsonWrite(&v, &written) && written.len == 0);
}

private void checkKeyRejected(string label, string key)
{
    JObjectB b;
    b.add(key, jNum(1));
    JVal v = b.build();
    Str written;
    bool ok = jsonWrite(&v, &written);
    check(label, !ok && written.len == 0);
    jsonFree(&v);
}

private void checkNestedValueRejected(string label, string text)
{
    JArrB inner;
    inner.add(jStrLit(text));
    JArrB outer;
    outer.add(jNum(1));
    outer.add(inner.build());
    JVal v = outer.build();
    Str written;
    bool ok = jsonWrite(&v, &written);
    check(label, !ok && written.len == 0);
    jsonFree(&v);
}

private void checkNestedKeyRejected(string label, string key)
{
    JObjectB inner;
    inner.add(key, jNum(1));
    JArrB outer;
    outer.add(jNum(1));
    outer.add(inner.build());
    JVal v = outer.build();
    Str written;
    bool ok = jsonWrite(&v, &written);
    check(label, !ok && written.len == 0);
    jsonFree(&v);
}

private bool writeStrictRoundTrip(const(JVal)* src, JVal* dst, Str* written)
{
    if (!jsonWrite(src, written))
        return false;
    string text = written.str();
    return jsonParseStrict(text.ptr, text.length, dst);
}

extern (C) int main()
{
    foreach (value; [long.min, -9007199254740993L, 9007199254740993L, long.max])
    {
        JVal original = jNumInt(value);
        Str encoded;
        JVal decoded;
        Str rewritten;
        check("exact signed integer round trip", jsonWrite(&original, &encoded)
            && jsonParseStrict(encoded.data, encoded.len, &decoded)
            && decoded.isInteger && decoded.integer == value
            && jsonWrite(&decoded, &rewritten) && rewritten.str() == encoded.str());
    }
    check("object parses", parseOk("{\"a\":1}"));
    check("empty array parses", parseOk("[]"));
    check("empty object parses", parseOk("{}"));
    check("nested parses", parseOk("{\"a\":[1,{\"b\":null}],\"c\":true}"));
    check("whitespace tolerated", parseOk("  { \"a\" : 1 }  "));

    check("valid: 0", parseNum("0", 0));
    check("valid: -0", parseNum("-0", 0));
    check("valid: 1", parseNum("1", 1));
    check("valid: -1", parseNum("-1", -1));
    check("valid: 123", parseNum("123", 123));
    check("valid: 0.5", parseNum("0.5", 0.5));
    check("valid: -0.5", parseNum("-0.5", -0.5));
    check("valid: 2.25", parseNum("2.25", 2.25));
    check("valid: 1e5", parseNum("1e5", 100000));
    check("valid: 1E5", parseNum("1E5", 100000));
    check("valid: 1e+5", parseNum("1e+5", 100000));
    check("valid: 1e-5", parseNum("1e-5", 0.00001));
    check("valid: -1.5e3", parseNum("-1.5e3", -1500));
    check("valid: 4294967296", parseNum("4294967296", 4294967296));

    check("reject: +123", !parseOk("+123"));
    check("reject: 01", !parseOk("01"));
    check("reject: .5", !parseOk(".5"));
    check("reject: 1.", !parseOk("1."));
    check("reject: 1e", !parseOk("1e"));
    check("reject: 1e+", !parseOk("1e+"));
    check("reject: -", !parseOk("-"));
    check("reject: 0x10", !parseOk("0x10"));
    check("reject: 1.2.3", !parseOk("1.2.3"));
    check("reject: --1", !parseOk("--1"));
    check("reject: 1e999", !parseOk("1e999"));
    check("reject: -1e999", !parseOk("-1e999"));
    check("reject: 123abc", !parseOk("123abc"));
    check("reject: too long number", !parseOk("1234567890123456789012345678901234567890123456789012345678901234567890"));

    check("reject: empty", !parseOk(""));
    check("reject: trailing data", !parseOk("{} {}"));
    check("reject: unterminated object", !parseOk("{"));
    check("reject: unterminated array", !parseOk("[1,"));
    check("reject: unterminated string", !parseOk("\"abc"));
    check("reject: bad literal", !parseOk("tru"));
    check("reject: missing colon", !parseOk("{\"a\" 1}"));
    check("reject: missing comma", !parseOk("{\"a\":1 \"b\":2}"));

    JVal v;
    string helloSrc = "\"hello\"";
    check("string value parses", jsonParse(helloSrc.ptr, helloSrc.length, &v)
        && v.kind == JKind.jstr && v.str == "hello");
    string nlSrc = "\"a\\nb\"";
    check("escape newline parses", jsonParse(nlSrc.ptr, nlSrc.length, &v)
        && v.str.length == 3 && v.str[1] == '\n');
    string quoteSrc = "\"a\\\"b\"";
    check("escape quote parses", jsonParse(quoteSrc.ptr, quoteSrc.length, &v)
        && v.str.length == 3 && v.str[1] == '"');
    string bsSrc = "\"a\\\\b\"";
    check("escape backslash parses", jsonParse(bsSrc.ptr, bsSrc.length, &v)
        && v.str.length == 3 && v.str[1] == '\\');
    string uniSrc = "\"a\\u0001b\"";
    check("escape unicode parses", jsonParse(uniSrc.ptr, uniSrc.length, &v)
        && v.str.length == 3 && v.str[1] == 1);

    check("reject: literal newline in string", !parseOk("\"a\x0Ab\""));
    check("reject: invalid utf8 byte", !parseOk("\"\xFF\""));
    check("reject: overlong e0 80 80", !parseOk("\"\xE0\x80\x80\""));
    check("reject: encoded surrogate ed a0 80", !parseOk("\"\xED\xA0\x80\""));
    check("reject: truncated utf8 sequence", !parseOk("\"\xC3\""));
    check("reject: f5 lead byte", !parseOk("\"\xF5\x80\x80\x80\""));
    check("reject: c0 overlong lead", !parseOk("\"\xC0\xAF\""));

    JVal utfVal;
    string twoByteSrc = "\"caf\xC3\xA9\"";
    check("two-byte utf8 parses", jsonParse(twoByteSrc.ptr, twoByteSrc.length, &utfVal)
        && utfVal.kind == JKind.jstr && utfVal.str.length == 5
        && utfVal.str[0] == 'c' && utfVal.str[1] == 'a' && utfVal.str[2] == 'f'
        && utfVal.str[3] == cast(char) 0xC3 && utfVal.str[4] == cast(char) 0xA9);
    JVal fourByteVal;
    string fourByteSrc = "\"\xF0\x9F\x98\x80\"";
    check("four-byte utf8 parses", jsonParse(fourByteSrc.ptr, fourByteSrc.length, &fourByteVal)
        && fourByteVal.kind == JKind.jstr && fourByteVal.str.length == 4
        && fourByteVal.str[0] == cast(char) 0xF0
        && fourByteVal.str[1] == cast(char) 0x9F
        && fourByteVal.str[2] == cast(char) 0x98
        && fourByteVal.str[3] == cast(char) 0x80);
    Str utfOut;
    jsonWrite(&utfVal, &utfOut);
    checkStr("two-byte utf8 roundtrip", utfOut.str(), "\"caf\xC3\xA9\"");
    JVal utfReparsed;
    check("utf8 roundtrip parses", jsonParse(utfOut.str().ptr, utfOut.str().length, &utfReparsed)
        && utfReparsed.kind == JKind.jstr && utfReparsed.str == utfVal.str);
    Str fourOut;
    jsonWrite(&fourByteVal, &fourOut);
    checkStr("four-byte utf8 roundtrip", fourOut.str(), "\"\xF0\x9F\x98\x80\"");

    check("reject: isolated high surrogate", !parseOk("\"\\uD800\""));
    check("reject: isolated low surrogate", !parseOk("\"\\uDFFF\""));
    check("reject: high surrogate then ascii", !parseOk("\"\\uD800A\""));
    check("reject: high surrogate then high", !parseOk("\"\\uD800\\uD83D\""));
    check("reject: high surrogate then non-low", !parseOk("\"\\uD800\\u0041\""));

    JVal pairVal;
    string pairSrc = "\"\\uD83D\\uDE00\"";
    check("surrogate pair parses", jsonParse(pairSrc.ptr, pairSrc.length, &pairVal)
        && pairVal.kind == JKind.jstr && pairVal.str.length == 4
        && pairVal.str[0] == cast(char) 0xF0
        && pairVal.str[1] == cast(char) 0x9F
        && pairVal.str[2] == cast(char) 0x98
        && pairVal.str[3] == cast(char) 0x80);

    check("parse rejects standalone continuation byte in key", !parseStrictOk("{\"\x80\":1}"));
    check("parse rejects truncated sequence in key", !parseStrictOk("{\"\xC3\":1}"));
    check("parse rejects encoded surrogate in key", !parseStrictOk("{\"\xED\xA0\x80\":1}"));
    check("parse accepts plane-one utf8", parseStrictOk("\"\xF1\x80\x80\x80\""));
    check("parse accepts extended four-byte sequence", parseStrictOk("\"\xF1\x92\x80\x80\""));
    check("parse accepts plane-one utf8 key", parseStrictOk("{\"\xF1\x80\x80\x80\":1}"));

    checkValueRejected("write rejects standalone continuation byte", "\x80");
    checkValueRejected("write rejects trailing continuation byte", "\xBF");
    checkValueRejected("write rejects invalid continuation byte", "\xC3\x28");
    checkValueRejected("write rejects truncated two-byte sequence", "\xC3");
    checkValueRejected("write rejects truncated three-byte sequence", "\xE2\x82");
    checkValueRejected("write rejects truncated four-byte sequence", "\xF0\x9F\x98");
    checkValueRejected("write rejects overlong two-byte sequence", "\xC0\xAF");
    checkValueRejected("write rejects overlong three-byte sequence", "\xE0\x80\x80");
    checkValueRejected("write rejects overlong four-byte sequence", "\xF0\x80\x80\x80");
    checkValueRejected("write rejects encoded high surrogate", "\xED\xA0\x80");
    checkValueRejected("write rejects encoded low surrogate", "\xED\xBF\xBF");
    checkValueRejected("write rejects code point above maximum", "\xF4\x90\x80\x80");
    checkValueRejected("write rejects invalid lead byte", "\xF5\x80\x80\x80");

    checkKeyRejected("write rejects continuation byte in key", "\x80");
    checkKeyRejected("write rejects invalid continuation byte in key", "\xC3\x28");
    checkKeyRejected("write rejects truncated sequence in key", "\xC3");
    checkKeyRejected("write rejects overlong sequence in key", "\xE0\x80\x80");
    checkKeyRejected("write rejects encoded surrogate in key", "\xED\xA0\x80");
    checkKeyRejected("write rejects code point above maximum in key", "\xF4\x90\x80\x80");

    checkNestedValueRejected("write rejects invalid utf8 in nested value", "\x80");
    checkNestedValueRejected("write rejects truncated utf8 in nested value", "\xE2\x82");
    checkNestedValueRejected("write rejects surrogate in nested value", "\xED\xA0\x80");
    checkNestedKeyRejected("write rejects invalid utf8 in nested key", "\x80");
    checkNestedKeyRejected("write rejects surrogate in nested key", "\xED\xA0\x80");

    JVal multiVal = jStrLit("caf\xC3\xA9 \xE4\xBD\xA0\xE5\xA5\xBD \xF0\x9F\x98\x80");
    Str multiOut;
    JVal multiParsed;
    check("write accepts multilingual text", writeStrictRoundTrip(&multiVal, &multiParsed, &multiOut));
    checkStr("multilingual text written", multiOut.str(),
        "\"caf\xC3\xA9 \xE4\xBD\xA0\xE5\xA5\xBD \xF0\x9F\x98\x80\"");
    check("multilingual text round-trips", multiParsed.kind == JKind.jstr
        && multiParsed.str == "caf\xC3\xA9 \xE4\xBD\xA0\xE5\xA5\xBD \xF0\x9F\x98\x80");

    JVal controlVal = jStrLit("a\nb\tc\r\"d\\e\x01");
    Str controlOut;
    JVal controlParsed;
    check("write accepts escaped control characters", writeStrictRoundTrip(&controlVal, &controlParsed, &controlOut));
    checkStr("control characters written", controlOut.str(), "\"a\\nb\\tc\\r\\\"d\\\\e\\u0001\"");
    check("control characters round-trip", controlParsed.kind == JKind.jstr
        && controlParsed.str == "a\nb\tc\r\"d\\e\x01");

    JVal planeVal = jStrLit("\xF1\x80\x80\x80");
    Str planeOut;
    JVal planeParsed;
    check("write accepts plane-one utf8", writeStrictRoundTrip(&planeVal, &planeParsed, &planeOut));
    checkStr("plane-one utf8 written", planeOut.str(), "\"\xF1\x80\x80\x80\"");
    check("plane-one utf8 round-trips", planeParsed.kind == JKind.jstr
        && planeParsed.str == "\xF1\x80\x80\x80");

    JVal extendedUtf8Val = jStrLit("\xF1\x92\x80\x80");
    Str extendedOut;
    JVal extendedParsed;
    check("extended four-byte sequence round-trips",
        writeStrictRoundTrip(&extendedUtf8Val, &extendedParsed, &extendedOut)
        && extendedParsed.kind == JKind.jstr && extendedParsed.str == "\xF1\x92\x80\x80");

    JVal maxUtf8Val = jStrLit("\xF4\x8F\xBF\xBF");
    Str maxUtf8Out;
    JVal maxUtf8Parsed;
    check("write accepts maximum code point", writeStrictRoundTrip(&maxUtf8Val, &maxUtf8Parsed, &maxUtf8Out));
    check("maximum code point round-trips", maxUtf8Parsed.kind == JKind.jstr
        && maxUtf8Parsed.str == "\xF4\x8F\xBF\xBF");

    JObjectB keysB;
    keysB.add("caf\xC3\xA9", jNum(1));
    keysB.add("\xE4\xBD\xA0\xE5\xA5\xBD", jNum(2));
    keysB.add("\xF0\x9F\x98\x80", jNum(3));
    keysB.add("a\nb", jNum(4));
    JVal keysVal = keysB.build();
    Str keysOut;
    JVal keysParsed;
    check("write accepts multilingual keys", writeStrictRoundTrip(&keysVal, &keysParsed, &keysOut));
    checkStr("multilingual keys written", keysOut.str(),
        "{\"caf\xC3\xA9\":1,\"\xE4\xBD\xA0\xE5\xA5\xBD\":2,\"\xF0\x9F\x98\x80\":3,\"a\\nb\":4}");
    JVal* keyOne = jget(&keysParsed, "caf\xC3\xA9");
    JVal* keyTwo = jget(&keysParsed, "\xE4\xBD\xA0\xE5\xA5\xBD");
    JVal* keyThree = jget(&keysParsed, "\xF0\x9F\x98\x80");
    JVal* keyFour = jget(&keysParsed, "a\nb");
    check("multilingual keys round-trip", keyOne !is null && keyOne.num == 1
        && keyTwo !is null && keyTwo.num == 2
        && keyThree !is null && keyThree.num == 3
        && keyFour !is null && keyFour.num == 4);
    jsonFree(&keysVal);
    jsonFree(&keysParsed);

    JVal doc;
    string docSrc = "{\"name\":\"box\",\"faces\":[[0,1,2]],\"uv\":true,\"scale\":2.5,\"off\":null}";
    bool docOk = jsonParse(docSrc.ptr, docSrc.length, &doc);
    check("document parses", docOk);
    if (docOk)
    {
        JVal* name = jget(&doc, "name");
        check("doc name", name !is null && name.kind == JKind.jstr && name.str == "box");
        JVal* faces = jget(&doc, "faces");
        check("doc faces", faces !is null && faces.kind == JKind.jarr && faces.n == 1
            && faces.items[0].kind == JKind.jarr && faces.items[0].n == 3
            && faces.items[0].items[0].num == 0 && faces.items[0].items[2].num == 2);
        JVal* uv = jget(&doc, "uv");
        check("doc uv", uv !is null && uv.kind == JKind.jbool && uv.b);
        JVal* scale = jget(&doc, "scale");
        check("doc scale", scale !is null && scale.kind == JKind.jnum && scale.num == 2.5);
        JVal* off = jget(&doc, "off");
        check("doc off", off !is null && off.kind == JKind.jnull);
        check("doc missing key", jget(&doc, "nope") is null);
    }

    JObjectB ob;
    ob.add("name", jStr("box"));
    ob.add("count", jNumInt(42));
    ob.add("ratio", jNum(0.5));
    ob.add("ok", jBool(true));
    ob.add("nil", jNull());
    JArrB ab;
    ab.add(jNum(1));
    ab.add(jNum(2.5));
    ob.add("list", ab.build());
    JVal built = ob.build();
    Str s;
    jsonWrite(&built, &s);
    string text = s.str();
    checkStr("object written", text,
        "{\"name\":\"box\",\"count\":42,\"ratio\":0.5,\"ok\":true,\"nil\":null,\"list\":[1,2.5]}");

    JVal reparsed;
    check("roundtrip parses", jsonParse(text.ptr, text.length, &reparsed));
    JVal* rname = jget(&reparsed, "name");
    check("roundtrip name", rname !is null && rname.str == "box");
    JVal* rcount = jget(&reparsed, "count");
    check("roundtrip count", rcount !is null && rcount.num == 42);
    JVal* rlist = jget(&reparsed, "list");
    check("roundtrip list", rlist !is null && rlist.n == 2 && rlist.items[1].num == 2.5);

    JVal esVal = jStr("a\nb\"c\\d");
    Str es;
    jsonWrite(&esVal, &es);
    checkStr("string escaped", es.str(), "\"a\\nb\\\"c\\\\d\"");

    JVal nanVal = jNum(nanValue());
    Str nanOut;
    check("write rejects NaN", !jsonWrite(&nanVal, &nanOut));
    check("write emits nothing on NaN", nanOut.len == 0);
    JVal posInfVal = jNum(double.infinity);
    Str posInfOut;
    check("write rejects +Infinity", !jsonWrite(&posInfVal, &posInfOut));
    check("write emits nothing on +Infinity", posInfOut.len == 0);
    JVal negInfVal = jNum(-double.infinity);
    Str negInfOut;
    check("write rejects -Infinity", !jsonWrite(&negInfVal, &negInfOut));
    check("write emits nothing on -Infinity", negInfOut.len == 0);

    JArrB okInner;
    okInner.add(jNum(1));
    okInner.add(jNum(2.5));
    JArrB okOuter;
    okOuter.add(okInner.build());
    JVal okNested = okOuter.build();
    Str okOut;
    check("finite nested write succeeds", jsonWrite(&okNested, &okOut));
    checkStr("finite nested write output", okOut.str(), "[[1,2.5]]");
    jsonFree(&okNested);

    JArrB badInner;
    badInner.add(jNum(nanValue()));
    badInner.add(jNum(double.infinity));
    badInner.add(jNum(-double.infinity));
    JArrB badOuter;
    badOuter.add(jNum(1));
    badOuter.add(badInner.build());
    JVal badNested = badOuter.build();
    Str badOut;
    check("write rejects non-finite in nested array", !jsonWrite(&badNested, &badOut));
    check("nested non-finite write emits nothing", badOut.len == 0);
    jsonFree(&badNested);

    string[15] badInputs = [
        "[\"paint\",",
        "{\"a\":",
        "\"unterminated",
        "[\"paint\",\"x\",",
        "[1,",
        "{\"a\":1,",
        "{\"a\":\"b\",",
        "[[[1],",
        "{\"a\":{\"b\":",
        "[\"a\",",
        "{",
        "[",
        "\"abc",
        "[1,2",
        "{\"a\":1 \"b\":2}"
    ];
    bool malformedRejected = true;
    for (int i = 0; i < 1000; ++i)
    {
        for (size_t k = 0; k < badInputs.length; ++k)
        {
            JVal bv;
            if (jsonParse(badInputs[k].ptr, badInputs[k].length, &bv))
            {
                malformedRejected = false;
                jsonFree(&bv);
                break;
            }
        }
    }
    check("malformed inputs rejected over 1000 rounds", malformedRejected);

    bool parseFreeCycles = true;
    for (int i = 0; i < 500; ++i)
    {
        JVal cv;
        if (!jsonParse(docSrc.ptr, docSrc.length, &cv))
        {
            parseFreeCycles = false;
            break;
        }
        jsonFree(&cv);
    }
    check("repeated parse and free cycles", parseFreeCycles);

    JVal trailRes = jNum(3);
    string trailSrc = "{} {}";
    check("trailing data parse fails", !jsonParse(trailSrc.ptr, trailSrc.length, &trailRes));
    check("failed parse resets result", trailRes.kind == JKind.jnull
        && trailRes.items is null && trailRes.n == 0);

    JVal strictDup;
    string strictDupSrc = "{\"version\":1,\"version\":2}";
    check("strict rejects plain duplicate key", !jsonParseStrict(strictDupSrc.ptr, strictDupSrc.length, &strictDup));

    string escapedDupSrc = "{\"version\":1,\"\\u0076ersion\":2}";
    check("strict rejects escaped duplicate key", !jsonParseStrict(escapedDupSrc.ptr, escapedDupSrc.length, &strictDup));

    check("strict rejects nested duplicate key", !parseStrictOk("{\"a\":{\"b\":1,\"b\":2}}"));
    check("strict rejects duplicate inside array", !parseStrictOk("{\"a\":[{\"b\":1,\"b\":2}]}"));
    check("strict rejects repeated empty keys", !parseStrictOk("{\"\":\"a\",\"\":\"b\"}"));
    check("strict accepts distinct case keys", parseStrictOk("{\"Version\":1,\"version\":2}"));
    check("strict accepts sibling duplicate keys", parseStrictOk("{\"a\":{\"k\":1},\"b\":{\"k\":2}}"));

    string strictDocSrc = "{\"version\":1,\"name\":\"box\",\"items\":[{\"k\":1},{\"k\":2}]}";
    JVal strictDoc;
    bool strictDocOk = jsonParseStrict(strictDocSrc.ptr, strictDocSrc.length, &strictDoc);
    check("strict parses valid document", strictDocOk);
    if (strictDocOk)
    {
        JVal* strictVersion = jget(&strictDoc, "version");
        check("strict doc version", strictVersion !is null && strictVersion.num == 1);
        jsonFree(&strictDoc);
    }

    bool strictCycles = true;
    for (int i = 0; i < 200; ++i)
    {
        JVal cycVal;
        if (!jsonParseStrict(strictDocSrc.ptr, strictDocSrc.length, &cycVal))
        {
            strictCycles = false;
            break;
        }
        jsonFree(&cycVal);
    }
    check("strict parse and free cycles", strictCycles);

    JVal legacyDup;
    bool legacyDupOk = jsonParse(strictDupSrc.ptr, strictDupSrc.length, &legacyDup);
    check("legacy keeps both duplicate keys", legacyDupOk && legacyDup.on == 2);
    JVal* legacyVersion = legacyDupOk ? jget(&legacyDup, "version") : null;
    check("legacy jget returns first value", legacyVersion !is null && legacyVersion.num == 1);
    jsonFree(&legacyDup);

    string atLimitArrays = nestedArrayDoc(jMaxDepth);
    JVal limitArrays;
    bool limitArraysOk = jsonParse(atLimitArrays.ptr, atLimitArrays.length, &limitArrays);
    check("nested arrays at limit parse", limitArraysOk && limitArrays.kind == JKind.jarr);
    if (limitArraysOk)
    {
        Str limitOut;
        check("nested arrays at limit serialize", jsonWrite(&limitArrays, &limitOut));
        checkStr("nested arrays at limit serialize text", limitOut.str(), atLimitArrays);
    }
    jsonFree(&limitArrays);

    JVal limitArraysStrict;
    check("nested arrays at limit parse strict", jsonParseStrict(atLimitArrays.ptr, atLimitArrays.length, &limitArraysStrict));
    jsonFree(&limitArraysStrict);

    string atLimitObjects = nestedObjectDoc(jMaxDepth);
    JVal limitObjects;
    bool limitObjectsOk = jsonParse(atLimitObjects.ptr, atLimitObjects.length, &limitObjects);
    check("nested objects at limit parse", limitObjectsOk && limitObjects.kind == JKind.jobj);
    if (limitObjectsOk)
    {
        Str limitOut;
        check("nested objects at limit serialize", jsonWrite(&limitObjects, &limitOut));
        checkStr("nested objects at limit serialize text", limitOut.str(), atLimitObjects);
    }
    jsonFree(&limitObjects);

    JVal limitObjectsStrict;
    check("nested objects at limit parse strict", jsonParseStrict(atLimitObjects.ptr, atLimitObjects.length, &limitObjectsStrict));
    jsonFree(&limitObjectsStrict);

    string atLimitAlt = alternatingDoc(jMaxDepth);
    JVal limitAlt;
    bool limitAltOk = jsonParse(atLimitAlt.ptr, atLimitAlt.length, &limitAlt);
    check("alternating containers at limit parse", limitAltOk);
    if (limitAltOk)
    {
        Str limitOut;
        check("alternating containers at limit serialize", jsonWrite(&limitAlt, &limitOut));
        checkStr("alternating containers at limit serialize text", limitOut.str(), atLimitAlt);
    }
    jsonFree(&limitAlt);

    JVal limitAltStrict;
    check("alternating containers at limit parse strict", jsonParseStrict(atLimitAlt.ptr, atLimitAlt.length, &limitAltStrict));
    jsonFree(&limitAltStrict);

    string atLimitEmptyArrays = nestedEmptyArrayDoc(jMaxDepth);
    JVal limitEmptyArrays;
    check("nested empty arrays at limit parse", jsonParse(atLimitEmptyArrays.ptr, atLimitEmptyArrays.length, &limitEmptyArrays));
    jsonFree(&limitEmptyArrays);

    string atLimitEmptyObjects = nestedEmptyObjectDoc(jMaxDepth);
    JVal limitEmptyObjects;
    check("nested empty objects at limit parse", jsonParse(atLimitEmptyObjects.ptr, atLimitEmptyObjects.length, &limitEmptyObjects));
    jsonFree(&limitEmptyObjects);

    string overArrays = nestedArrayDoc(jMaxDepth + 1);
    JVal overArraysVal = JVal.init;
    check("nested arrays beyond limit rejected", !jsonParse(overArrays.ptr, overArrays.length, &overArraysVal)
        && overArraysVal.kind == JKind.jnull && overArraysVal.items is null);
    JVal overArraysStrict = JVal.init;
    check("nested arrays beyond limit rejected strict", !jsonParseStrict(overArrays.ptr, overArrays.length, &overArraysStrict)
        && overArraysStrict.kind == JKind.jnull && overArraysStrict.items is null);

    string overObjects = nestedObjectDoc(jMaxDepth + 1);
    JVal overObjectsVal = JVal.init;
    check("nested objects beyond limit rejected", !jsonParse(overObjects.ptr, overObjects.length, &overObjectsVal)
        && overObjectsVal.kind == JKind.jnull && overObjectsVal.ovals is null);
    JVal overObjectsStrict = JVal.init;
    check("nested objects beyond limit rejected strict", !jsonParseStrict(overObjects.ptr, overObjects.length, &overObjectsStrict)
        && overObjectsStrict.kind == JKind.jnull && overObjectsStrict.ovals is null);

    string overAlt = alternatingDoc(jMaxDepth + 1);
    JVal overAltVal = JVal.init;
    check("alternating containers beyond limit rejected", !jsonParse(overAlt.ptr, overAlt.length, &overAltVal)
        && overAltVal.kind == JKind.jnull);
    JVal overAltStrict = JVal.init;
    check("alternating containers beyond limit rejected strict", !jsonParseStrict(overAlt.ptr, overAlt.length, &overAltStrict)
        && overAltStrict.kind == JKind.jnull);

    string siblingSrc = unfinishedSiblingDoc(jMaxDepth + 1);
    JVal siblingVal = JVal.init;
    check("unfinished document with allocated sibling rejected", !jsonParse(siblingSrc.ptr, siblingSrc.length, &siblingVal)
        && siblingVal.kind == JKind.jnull && siblingVal.items is null);
    JVal siblingStrict = JVal.init;
    check("unfinished document with sibling rejected strict", !jsonParseStrict(siblingSrc.ptr, siblingSrc.length, &siblingStrict)
        && siblingStrict.kind == JKind.jnull && siblingStrict.items is null);

    JVal afterDeep;
    string afterDeepSrc = "{\"ok\":true,\"list\":[1,2,{\"inner\":\"x\"}]}";
    bool afterDeepOk = jsonParse(afterDeepSrc.ptr, afterDeepSrc.length, &afterDeep);
    check("ordinary parse succeeds after deep failure", afterDeepOk
        && afterDeep.kind == JKind.jobj && afterDeep.on == 2);
    jsonFree(&afterDeep);

    jsonFree(&built);
    jsonFree(&reparsed);
    check("jsonFree survived", true);

    return report("json_test");
}
