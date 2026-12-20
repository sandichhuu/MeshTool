module harness;

import core.stdc.stdio;

__gshared int failures = 0;
__gshared int checks = 0;

private void emit(string s)
{
    fwrite(s.ptr, 1, s.length, stderr);
}

private void putCount(long v)
{
    char[24] tmp;
    size_t n = 0;
    bool neg = v < 0;
    ulong uv = neg ? cast(ulong)(-(v + 1)) + 1 : cast(ulong) v;
    do
    {
        tmp[n++] = cast(char)('0' + uv % 10);
        uv /= 10;
    } while (uv);
    if (neg)
        tmp[n++] = '-';
    while (n)
        fputc(tmp[--n], stderr);
}

void check(string label, bool ok)
{
    checks++;
    if (!ok)
    {
        failures++;
        emit(label);
        fputc('\n', stderr);
    }
}

void checkNear(string label, double v, double expect, double tol)
{
    checks++;
    double diff = v - expect;
    if (diff < 0)
        diff = -diff;
    if (!(diff <= tol))
    {
        failures++;
        emit(label);
        fputc('\n', stderr);
    }
}

void checkStr(string label, string got, string want)
{
    checks++;
    bool ok = got.length == want.length;
    if (ok)
    {
        for (size_t i = 0; i < want.length; ++i)
        {
            if (got[i] != want[i])
            {
                ok = false;
                break;
            }
        }
    }
    if (!ok)
    {
        failures++;
        emit(label);
        fputc('\n', stderr);
    }
}

int report(string name)
{
    emit(name);
    emit(": ");
    putCount(checks - failures);
    emit("/");
    putCount(checks);
    if (failures)
    {
        emit(" checks passed, ");
        putCount(failures);
        emit(" FAILED\n");
        return 1;
    }
    emit(" checks passed\n");
    return 0;
}