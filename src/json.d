module json;

import core.stdc.stdlib;
import core.stdc.errno;
import core.stdc.string;
import core.stdc.math;
import util;

enum size_t jMaxDepth = 128;

enum JKind : int
{
    jnull,
    jbool,
    jnum,
    jstr,
    jarr,
    jobj
}

struct JVal
{
    JKind kind = JKind.jnull;
    bool b = false;
    bool isInteger = false;
    long integer = 0;
    double num = 0;
    string str = null;
    JVal* items = null;
    size_t n = 0;
    string[] keys = null;
    JVal* ovals = null;
    size_t on = 0;
}

string ownedString(string s)
{
    char* buf = cast(char*) xmalloc(s.length + 1);
    if (s.length)
        memcpy(buf, s.ptr, s.length);
    buf[s.length] = 0;
    return cast(string) buf[0 .. s.length];
}

JVal jNull()
{
    JVal r;
    return r;
}

JVal jBool(bool v)
{
    JVal r;
    r.kind = JKind.jbool;
    r.b = v;
    return r;
}

JVal jNum(double v)
{
    JVal r;
    r.kind = JKind.jnum;
    r.num = v;
    return r;
}

JVal jNumInt(long v)
{
    JVal r = jNum(cast(double) v);
    r.isInteger = true;
    r.integer = v;
    return r;
}

JVal jStr(string s)
{
    JVal r;
    r.kind = JKind.jstr;
    r.str = ownedString(s);
    return r;
}

JVal jStrLit(string s)
{
    JVal r;
    r.kind = JKind.jstr;
    r.str = s;
    return r;
}

struct JArrB
{
    Arr!JVal vals;

    void add(JVal v)
    {
        vals.add(v);
    }

    void dispose()
    {
        for (size_t i = 0; i < vals.len; ++i)
            jDisposeValue(&vals.data[i]);
        vals.dispose();
    }

    JVal build()
    {
        JVal r;
        r.kind = JKind.jarr;
        if (vals.len)
        {
            r.items = cast(JVal*) xmalloc(vals.len * JVal.sizeof);
            memcpy(r.items, vals.data, vals.len * JVal.sizeof);
        }
        r.n = vals.len;
        vals.dispose();
        return r;
    }
}

struct JObjectB
{
    Arr!string keys;
    Arr!JVal vals;

    void add(string k, JVal v)
    {
        keys.add(k);
        vals.add(v);
    }

    void dispose()
    {
        for (size_t i = 0; i < keys.len; ++i)
            free(cast(void*) keys.data[i].ptr);
        for (size_t i = 0; i < vals.len; ++i)
            jDisposeValue(&vals.data[i]);
        keys.dispose();
        vals.dispose();
    }

    JVal build()
    {
        JVal r;
        r.kind = JKind.jobj;
        if (vals.len)
        {
            string* kp = cast(string*) xmalloc(string.sizeof * keys.len);
            memcpy(kp, keys.data, string.sizeof * keys.len);
            r.keys = kp[0 .. keys.len];
            r.ovals = cast(JVal*) xmalloc(vals.len * JVal.sizeof);
            memcpy(r.ovals, vals.data, vals.len * JVal.sizeof);
        }
        r.on = vals.len;
        keys.dispose();
        vals.dispose();
        return r;
    }
}

JVal* jget(JVal* obj, string key)
{
    if (!obj || obj.kind != JKind.jobj)
        return null;
    for (size_t i = 0; i < obj.on; ++i)
    {
        if (obj.keys[i] == key)
            return &obj.ovals[i];
    }
    return null;
}

void jsonFree(JVal* v)
{
    if (!v)
        return;
    for (size_t i = 0; i < v.n; ++i)
        jsonFree(&v.items[i]);
    free(v.items);
    v.items = null;
    v.n = 0;
    for (size_t i = 0; i < v.on; ++i)
        jsonFree(&v.ovals[i]);
    free(v.ovals);
    free(cast(void*) v.keys.ptr);
    v.ovals = null;
    v.on = 0;
    v.keys = null;
}

private void jDisposeValue(JVal* v)
{
    if (!v)
        return;
    if (v.kind == JKind.jstr)
        free(cast(void*) v.str.ptr);
    jsonFree(v);
    v.str = null;
}

struct JParser
{
    const(char)* src;
    size_t len;
    size_t pos;
    string err;
    bool strict;
}

private bool jws(JParser* p)
{
    while (p.pos < p.len)
    {
        char c = p.src[p.pos];
        if (c == ' ' || c == '\t' || c == '\r' || c == '\n')
            p.pos++;
        else
            break;
    }
    return true;
}

private bool jFail(JParser* p, string msg)
{
    p.err = msg;
    return false;
}

private bool jExpect(JParser* p, char c)
{
    jws(p);
    if (p.pos >= p.len || p.src[p.pos] != c)
        return jFail(p, "unexpected token");
    p.pos++;
    return true;
}

private void jPutUtf8(Str* s, uint cp)
{
    if (cp < 0x80)
        s.addc(cast(char) cp);
    else if (cp < 0x800)
    {
        s.addc(cast(char)(0xC0 | (cp >> 6)));
        s.addc(cast(char)(0x80 | (cp & 0x3F)));
    }
    else if (cp < 0x10000)
    {
        s.addc(cast(char)(0xE0 | (cp >> 12)));
        s.addc(cast(char)(0x80 | ((cp >> 6) & 0x3F)));
        s.addc(cast(char)(0x80 | (cp & 0x3F)));
    }
    else
    {
        s.addc(cast(char)(0xF0 | (cp >> 18)));
        s.addc(cast(char)(0x80 | ((cp >> 12) & 0x3F)));
        s.addc(cast(char)(0x80 | ((cp >> 6) & 0x3F)));
        s.addc(cast(char)(0x80 | (cp & 0x3F)));
    }
}

private uint jHex4(JParser* p)
{
    if (p.pos + 4 > p.len)
        return 0xFFFFFFFFu;
    uint v = 0;
    for (int i = 0; i < 4; ++i)
    {
        char c = p.src[p.pos + i];
        uint d;
        if (c >= '0' && c <= '9')
            d = cast(uint)(c - '0');
        else if (c >= 'a' && c <= 'f')
            d = cast(uint)(c - 'a' + 10);
        else if (c >= 'A' && c <= 'F')
            d = cast(uint)(c - 'A' + 10);
        else
            return 0xFFFFFFFFu;
        v = (v << 4) | d;
    }
    p.pos += 4;
    return v;
}

private size_t utf8SequenceLength(const(char)* src, size_t len, size_t pos)
{
    ubyte b0 = cast(ubyte) src[pos];
    if (b0 < 0x80)
        return 1;
    size_t need = 0;
    ubyte min1 = 0x80;
    ubyte max1 = 0xBF;
    if (b0 >= 0xC2 && b0 <= 0xDF)
        need = 2;
    else if (b0 == 0xE0)
    {
        need = 3;
        min1 = 0xA0;
    }
    else if (b0 >= 0xE1 && b0 <= 0xEC)
        need = 3;
    else if (b0 == 0xED)
    {
        need = 3;
        max1 = 0x9F;
    }
    else if (b0 >= 0xEE && b0 <= 0xEF)
        need = 3;
    else if (b0 == 0xF0)
    {
        need = 4;
        min1 = 0x90;
    }
    else if (b0 >= 0xF1 && b0 <= 0xF3)
        need = 4;
    else if (b0 == 0xF4)
    {
        need = 4;
        max1 = 0x8F;
    }
    else
        return 0;
    if (pos + need > len)
        return 0;
    ubyte b1 = cast(ubyte) src[pos + 1];
    if (b1 < min1 || b1 > max1)
        return 0;
    for (size_t i = 2; i < need; ++i)
    {
        ubyte b = cast(ubyte) src[pos + i];
        if (b < 0x80 || b > 0xBF)
            return 0;
    }
    return need;
}

private bool jAppendRawUtf8(JParser* p, Str* res)
{
    size_t n = utf8SequenceLength(p.src, p.len, p.pos);
    if (!n)
        return jFail(p, "invalid UTF-8 sequence");
    res.add(p.src[p.pos .. p.pos + n]);
    p.pos += n;
    return true;
}

private bool jParseString(JParser* p, Str* res)
{
    if (!jExpect(p, '"'))
        return false;
    while (true)
    {
        if (p.pos >= p.len)
            return jFail(p, "unterminated string");
        char c = p.src[p.pos];
        if (c == '"')
        {
            p.pos++;
            return true;
        }
        if (c == '\\')
        {
            p.pos++;
            if (p.pos >= p.len)
                return jFail(p, "unterminated escape");
            char e = p.src[p.pos++];
            switch (e)
            {
            case '"': res.addc('"'); break;
            case '\\': res.addc('\\'); break;
            case '/': res.addc('/'); break;
            case 'b': res.addc('\b'); break;
            case 'f': res.addc('\f'); break;
            case 'n': res.addc('\n'); break;
            case 'r': res.addc('\r'); break;
            case 't': res.addc('\t'); break;
            case 'u':
            {
                uint cp = jHex4(p);
                if (cp == 0xFFFFFFFFu)
                    return jFail(p, "bad unicode escape");
                if (cp >= 0xD800 && cp <= 0xDBFF && p.pos + 2 <= p.len
                    && p.src[p.pos] == '\\' && p.src[p.pos + 1] == 'u')
                {
                    size_t save = p.pos;
                    p.pos += 2;
                    uint lo = jHex4(p);
                    if (lo >= 0xDC00 && lo <= 0xDFFF)
                        cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
                    else
                        p.pos = save;
                }
                if (cp >= 0xD800 && cp <= 0xDFFF)
                    return jFail(p, "unpaired surrogate");
                jPutUtf8(res, cp);
                break;
            }
            default:
                return jFail(p, "invalid escape");
            }
        }
        else
        {
            ubyte u = c;
            if (u < 0x20)
                return jFail(p, "unescaped control character");
            if (u < 0x80)
            {
                res.addc(c);
                p.pos++;
            }
            else if (!jAppendRawUtf8(p, res))
                return false;
        }
    }
}

private bool jKeyMatches(string a, string b)
{
    if (a.length != b.length)
        return false;
    for (size_t i = 0; i < a.length; ++i)
    {
        if (a[i] != b[i])
            return false;
    }
    return true;
}

private bool jObjectHas(JObjectB* b, string key)
{
    for (size_t i = 0; i < b.keys.len; ++i)
    {
        if (jKeyMatches(b.keys.data[i], key))
            return true;
    }
    return false;
}

private bool jParseValue(JParser* p, size_t depth, JVal* res)
{
    jws(p);
    if (p.pos >= p.len)
        return jFail(p, "unexpected end");
    char c = p.src[p.pos];
    if (c == '{')
    {
        if (depth >= jMaxDepth)
            return jFail(p, "nesting too deep");
        p.pos++;
        JObjectB b;
        jws(p);
        if (p.pos < p.len && p.src[p.pos] == '}')
        {
            p.pos++;
            *res = b.build();
            return true;
        }
        while (true)
        {
            Str ks;
            if (!jParseString(p, &ks))
            {
                free(cast(void*) ks.data);
                b.dispose();
                return false;
            }
            if (p.strict && jObjectHas(&b, ks.str()))
            {
                free(cast(void*) ks.data);
                b.dispose();
                return jFail(p, "duplicate object key");
            }
            if (!jExpect(p, ':'))
            {
                free(cast(void*) ks.data);
                b.dispose();
                return false;
            }
            JVal v;
            if (!jParseValue(p, depth + 1, &v))
            {
                free(cast(void*) ks.data);
                b.dispose();
                return false;
            }
            b.add(ownedString(ks.str()), v);
            free(cast(void*) ks.data);
            jws(p);
            if (p.pos < p.len && p.src[p.pos] == ',')
            {
                p.pos++;
                continue;
            }
            break;
        }
        if (!jExpect(p, '}'))
        {
            b.dispose();
            return false;
        }
        *res = b.build();
        return true;
    }
    if (c == '[')
    {
        if (depth >= jMaxDepth)
            return jFail(p, "nesting too deep");
        p.pos++;
        JArrB b;
        jws(p);
        if (p.pos < p.len && p.src[p.pos] == ']')
        {
            p.pos++;
            *res = b.build();
            return true;
        }
        while (true)
        {
            JVal v;
            if (!jParseValue(p, depth + 1, &v))
            {
                b.dispose();
                return false;
            }
            b.add(v);
            jws(p);
            if (p.pos < p.len && p.src[p.pos] == ',')
            {
                p.pos++;
                continue;
            }
            break;
        }
        if (!jExpect(p, ']'))
        {
            b.dispose();
            return false;
        }
        *res = b.build();
        return true;
    }
    if (c == '"')
    {
        Str ks;
        if (!jParseString(p, &ks))
        {
            free(cast(void*) ks.data);
            return false;
        }
        res.kind = JKind.jstr;
        res.str = ownedString(ks.str());
        free(cast(void*) ks.data);
        return true;
    }
    if (jMatchLit(p, "true"))
    {
        *res = jBool(true);
        return true;
    }
    if (jMatchLit(p, "false"))
    {
        *res = jBool(false);
        return true;
    }
    if (jMatchLit(p, "null"))
    {
        *res = jNull();
        return true;
    }
    return jParseNumber(p, res);
}

private bool jMatchLit(JParser* p, string lit)
{
    if (p.len - p.pos < lit.length)
        return false;
    for (size_t i = 0; i < lit.length; ++i)
    {
        if (p.src[p.pos + i] != lit[i])
            return false;
    }
    p.pos += lit.length;
    return true;
}

private bool jParseNumber(JParser* p, JVal* res)
{
    size_t start = p.pos;
    if (p.pos < p.len && p.src[p.pos] == '-')
        p.pos++;
    if (p.pos < p.len && p.src[p.pos] == '0')
    {
        p.pos++;
    }
    else
    {
        size_t d0 = p.pos;
        while (p.pos < p.len && p.src[p.pos] >= '0' && p.src[p.pos] <= '9')
            p.pos++;
        if (p.pos == d0)
            return jFail(p, "invalid number");
    }
    size_t integerEnd = p.pos;
    if (p.pos < p.len && p.src[p.pos] == '.')
    {
        p.pos++;
        size_t f0 = p.pos;
        while (p.pos < p.len && p.src[p.pos] >= '0' && p.src[p.pos] <= '9')
            p.pos++;
        if (p.pos == f0)
            return jFail(p, "invalid number");
    }
    if (p.pos < p.len && (p.src[p.pos] == 'e' || p.src[p.pos] == 'E'))
    {
        p.pos++;
        if (p.pos < p.len && (p.src[p.pos] == '+' || p.src[p.pos] == '-'))
            p.pos++;
        size_t x0 = p.pos;
        while (p.pos < p.len && p.src[p.pos] >= '0' && p.src[p.pos] <= '9')
            p.pos++;
        if (p.pos == x0)
            return jFail(p, "invalid number");
    }
    size_t n = p.pos - start;
    if (n > 63)
        return jFail(p, "number too long");
    char[64] buf;
    memcpy(buf.ptr, p.src + start, n);
    buf[n] = 0;
    if (integerEnd == p.pos)
    {
        errno = 0;
        long value = strtoll(buf.ptr, null, 10);
        if (errno != ERANGE)
        {
            *res = jNumInt(value);
            return true;
        }
    }
    double v = strtod(buf.ptr, null);
    if (!isfinite(v))
        return jFail(p, "number out of range");
    *res = jNum(v);
    return true;
}

private bool jsonParseCore(const(char)* src, size_t len, JVal* res, bool strict)
{
    JParser p;
    p.src = src;
    p.len = len;
    p.pos = 0;
    p.strict = strict;
    if (!jParseValue(&p, 0, res))
        return false;
    jws(&p);
    if (p.pos != p.len)
    {
        jDisposeValue(res);
        *res = JVal.init;
        return jFail(&p, "trailing data");
    }
    return true;
}

bool jsonParse(const(char)* src, size_t len, JVal* res)
{
    return jsonParseCore(src, len, res, false);
}

bool jsonParseStrict(const(char)* src, size_t len, JVal* res)
{
    return jsonParseCore(src, len, res, true);
}

private bool jsonString(string s, Str* res)
{
    res.addc('"');
    size_t i = 0;
    while (i < s.length)
    {
        char c = s[i];
        ubyte u = c;
        if (u < 0x80)
        {
            if (c == '"')
                res.add("\\\"");
            else if (c == '\\')
                res.add("\\\\");
            else if (c == '\n')
                res.add("\\n");
            else if (c == '\r')
                res.add("\\r");
            else if (c == '\t')
                res.add("\\t");
            else if (u < 0x20)
            {
                static const(char)[] hex = "0123456789abcdef";
                res.add("\\u00");
                res.addc(hex[(u >> 4) & 15]);
                res.addc(hex[u & 15]);
            }
            else
                res.addc(c);
            i++;
        }
        else
        {
            size_t n = utf8SequenceLength(s.ptr, s.length, i);
            if (!n)
                return false;
            res.add(s[i .. i + n]);
            i += n;
        }
    }
    res.addc('"');
    return true;
}

private bool jsonWriteFail(Str* res)
{
    res.len = 0;
    if (res.data !is null)
        res.data[0] = 0;
    return false;
}

bool jsonWrite(const(JVal)* v, Str* res)
{
    final switch (v.kind)
    {
    case JKind.jnull:
        res.add("null");
        break;
    case JKind.jbool:
        res.add(v.b ? "true" : "false");
        break;
    case JKind.jnum:
        if (!isfinite(v.num))
            return jsonWriteFail(res);
        if (v.isInteger && v.num == cast(double) v.integer)
            res.addInt(v.integer);
        else
            res.addReal(v.num);
        break;
    case JKind.jstr:
        if (!jsonString(v.str, res))
            return jsonWriteFail(res);
        break;
    case JKind.jarr:
        res.addc('[');
        for (size_t i = 0; i < v.n; ++i)
        {
            if (i)
                res.addc(',');
            if (!jsonWrite(&v.items[i], res))
                return false;
        }
        res.addc(']');
        break;
    case JKind.jobj:
        res.addc('{');
        for (size_t i = 0; i < v.on; ++i)
        {
            if (i)
                res.addc(',');
            if (!jsonString(v.keys[i], res))
                return jsonWriteFail(res);
            res.addc(':');
            if (!jsonWrite(&v.ovals[i], res))
                return false;
        }
        res.addc('}');
        break;
    }
    return true;
}


