module geom;

import core.stdc.math;

struct Vec2
{
    double x = 0;
    double y = 0;
}

struct Vec3
{
    double x = 0;
    double y = 0;
    double z = 0;
}

Vec3 v3(double x, double y, double z)
{
    Vec3 r;
    r.x = x;
    r.y = y;
    r.z = z;
    return r;
}

Vec3 vAdd(Vec3 a, Vec3 b)
{
    return v3(a.x + b.x, a.y + b.y, a.z + b.z);
}

Vec3 vSub(Vec3 a, Vec3 b)
{
    return v3(a.x - b.x, a.y - b.y, a.z - b.z);
}

Vec3 vScale(Vec3 a, double s)
{
    return v3(a.x * s, a.y * s, a.z * s);
}

double vDot(Vec3 a, Vec3 b)
{
    return a.x * b.x + a.y * b.y + a.z * b.z;
}

Vec3 vCross(Vec3 a, Vec3 b)
{
    return v3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x);
}

double vLen(Vec3 a)
{
    double ax = fabs(a.x);
    double ay = fabs(a.y);
    double az = fabs(a.z);
    double m = ax > ay ? ax : ay;
    if (az > m)
        m = az;
    if (m <= 0)
        return 0;
    double sx = a.x / m;
    double sy = a.y / m;
    double sz = a.z / m;
    return m * sqrt(sx * sx + sy * sy + sz * sz);
}

Vec3 vNorm(Vec3 a)
{
    double l = vLen(a);
    if (l < 1e-300)
        return v3(0, 0, 0);
    return vScale(a, 1 / l);
}

Vec3 newell(const(Vec3)* pts, size_t n)
{
    Vec3 r;
    if (n == 0)
        return r;
    Vec3 o = pts[0];
    for (size_t i = 0; i < n; ++i)
    {
        Vec3 a = vSub(pts[i], o);
        Vec3 b = vSub(pts[(i + 1) % n], o);
        r.x += (a.y - b.y) * (a.z + b.z);
        r.y += (a.z - b.z) * (a.x + b.x);
        r.z += (a.x - b.x) * (a.y + b.y);
    }
    return r;
}

double polyArea(const(Vec3)* pts, size_t n)
{
    return vLen(newell(pts, n)) * 0.5;
}

Vec3 centroid(const(Vec3)* pts, size_t n)
{
    Vec3 r;
    if (!n)
        return r;
    for (size_t i = 0; i < n; ++i)
        r = vAdd(r, pts[i]);
    return vScale(r, 1.0 / cast(double) n);
}

Vec3 basisU(Vec3 n)
{
    Vec3 up = v3(0, 1, 0);
    if (fabs(vDot(n, up)) > 0.9)
        up = v3(0, 0, 1);
    return vNorm(vCross(n, up));
}

double pointSegDist3(Vec3 p, Vec3 a, Vec3 b)
{
    Vec3 ab = vSub(b, a);
    double len2 = vDot(ab, ab);
    if (len2 <= 0)
        return vLen(vSub(p, a));
    Vec3 ap = vSub(p, a);
    double t = vDot(ap, ab) / len2;
    if (t < 0)
        t = 0;
    else if (t > 1)
        t = 1;
    Vec3 proj = vAdd(a, vScale(ab, t));
    return vLen(vSub(p, proj));
}

double segSegDist3(Vec3 p0, Vec3 p1, Vec3 q0, Vec3 q1)
{
    Vec3 u = vSub(p1, p0);
    Vec3 v = vSub(q1, q0);
    Vec3 w = vSub(p0, q0);
    double a = vDot(u, u);
    double b = vDot(u, v);
    double c = vDot(v, v);
    double d = vDot(u, w);
    double e = vDot(v, w);
    double denom = a * c - b * b;
    double scale = a * c + b * b;
    if (scale <= 0 || denom <= 0)
    {
        return parallelSegDist3(p0, p1, q0, q1);
    }
    if (denom <= scale * 1e-14)
    {
        return shallowSegSegDist3(p0, u, q0, q1);
    }
    double sN = b * e - c * d;
    double tN = a * e - b * d;
    double sD = denom;
    double tD = denom;
    if (sN < 0)
    {
        sN = 0;
        tN = e;
        tD = c;
    }
    else if (sN > sD)
    {
        sN = sD;
        tN = e + b;
        tD = c;
    }
    if (tN < 0)
    {
        tN = 0;
        if (-d < 0)
            sN = 0;
        else if (-d > a)
            sN = sD;
        else
        {
            sN = -d;
            sD = a;
        }
    }
    else if (tN > tD)
    {
        tN = tD;
        if (-d + b < 0)
            sN = 0;
        else if (-d + b > a)
            sN = sD;
        else
        {
            sN = -d + b;
            sD = a;
        }
    }
    double sn = sN / sD;
    double tn = tN / tD;
    if (sn < 0)
        sn = 0;
    if (sn > 1)
        sn = 1;
    if (tn < 0)
        tn = 0;
    if (tn > 1)
        tn = 1;
    Vec3 cp = vAdd(p0, vScale(u, sn));
    Vec3 cq = vAdd(q0, vScale(v, tn));
    return vLen(vSub(cp, cq));
}

private double shallowSegSegDist3(Vec3 p0, Vec3 u, Vec3 q0, Vec3 q1)
{
    double lo = 0;
    double hi = 1;
    for (int i = 0; i < 100; ++i)
    {
        double m1 = lo + (hi - lo) / 3;
        double m2 = hi - (hi - lo) / 3;
        Vec3 p1 = vAdd(p0, vScale(u, m1));
        Vec3 p2 = vAdd(p0, vScale(u, m2));
        if (pointSegDist3(p1, q0, q1) < pointSegDist3(p2, q0, q1))
            hi = m2;
        else
            lo = m1;
    }
    Vec3 mid = vAdd(p0, vScale(u, (lo + hi) * 0.5));
    return pointSegDist3(mid, q0, q1);
}

private double parallelSegDist3(Vec3 p0, Vec3 p1, Vec3 q0, Vec3 q1)
{
    Vec3 u = vSub(p1, p0);
    Vec3 v = vSub(q1, q0);
    double a = vDot(u, u);
    double c = vDot(v, v);
    if (a <= 0 && c <= 0)
        return vLen(vSub(p0, q0));
    if (a <= 0)
        return pointSegDist3(p0, q0, q1);
    if (c <= 0)
        return pointSegDist3(q0, p0, p1);
    Vec3 un = vScale(u, 1 / sqrt(a));
    Vec3 w = vSub(p0, q0);
    double wp = vDot(w, un);
    Vec3 wperp = vSub(w, vScale(un, wp));
    double h = vLen(wperp);
    double tp = vDot(v, un);
    double plo = wp < wp + sqrt(a) ? wp : wp + sqrt(a);
    double phi = wp < wp + sqrt(a) ? wp + sqrt(a) : wp;
    double qlo = tp < 0 ? tp : 0;
    double qhi = tp < 0 ? 0 : tp;
    double gap = 0;
    if (phi < qlo)
        gap = qlo - phi;
    else if (qhi < plo)
        gap = plo - qhi;
    return sqrt(h * h + gap * gap);
}

double cross2(Vec2 a, Vec2 b)
{
    return a.x * b.y - a.y * b.x;
}

double dot2(Vec2 a, Vec2 b)
{
    return a.x * b.x + a.y * b.y;
}

Vec2 sub2(Vec2 a, Vec2 b)
{
    Vec2 r;
    r.x = a.x - b.x;
    r.y = a.y - b.y;
    return r;
}

bool segsProperIntersect2(Vec2 p0, Vec2 p1, Vec2 q0, Vec2 q1)
{
    Vec2 r = sub2(p1, p0);
    Vec2 s = sub2(q1, q0);
    double denom = cross2(r, s);
    if (fabs(denom) < 1e-15)
        return false;
    Vec2 qp = sub2(q0, p0);
    double t = cross2(qp, s) / denom;
    double u = cross2(qp, r) / denom;
    const double eps = 1e-12;
    return t > eps && t < 1 - eps && u > eps && u < 1 - eps;
}

double distPointSeg2(Vec2 p, Vec2 a, Vec2 b)
{
    Vec2 ab = sub2(b, a);
    double len2 = dot2(ab, ab);
    if (len2 < 1e-30)
    {
        Vec2 d = sub2(p, a);
        return sqrt(dot2(d, d));
    }
    Vec2 ap = sub2(p, a);
    double t = dot2(ap, ab) / len2;
    if (t < 0)
        t = 0;
    if (t > 1)
        t = 1;
    Vec2 proj;
    proj.x = a.x + ab.x * t;
    proj.y = a.y + ab.y * t;
    Vec2 d = sub2(p, proj);
    return sqrt(dot2(d, d));
}

bool pointInPoly2(Vec2 p, const(Vec2)* pts, size_t n)
{
    const double eps = 1e-12;
    for (size_t i = 0; i < n; ++i)
    {
        if (distPointSeg2(p, pts[i], pts[(i + 1) % n]) < eps)
            return false;
    }
    bool inside = false;
    for (size_t i = 0, j = n - 1; i < n; j = i++)
    {
        Vec2 a = pts[i];
        Vec2 b = pts[j];
        if ((a.y > p.y) != (b.y > p.y)
            && p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x)
            inside = !inside;
    }
    return inside;
}

double signedArea2(const(Vec2)* pts, size_t n)
{
    if (n < 3)
        return 0;
    Vec2 o = pts[0];
    double s = 0;
    for (size_t i = 1; i + 1 < n; ++i)
    {
        Vec2 p = sub2(pts[i], o);
        Vec2 q = sub2(pts[i + 1], o);
        s += cross2(p, q);
    }
    return s * 0.5;
}

private double extent2(const(Vec2)* pts, size_t n)
{
    double minX = pts[0].x;
    double maxX = pts[0].x;
    double minY = pts[0].y;
    double maxY = pts[0].y;
    for (size_t i = 1; i < n; ++i)
    {
        if (pts[i].x < minX)
            minX = pts[i].x;
        if (pts[i].x > maxX)
            maxX = pts[i].x;
        if (pts[i].y < minY)
            minY = pts[i].y;
        if (pts[i].y > maxY)
            maxY = pts[i].y;
    }
    double w = maxX - minX;
    double h = maxY - minY;
    return w > h ? w : h;
}

private bool pointInPoly2Eps(Vec2 p, const(Vec2)* pts, size_t n, double eps)
{
    for (size_t i = 0; i < n; ++i)
    {
        if (distPointSeg2(p, pts[i], pts[(i + 1) % n]) < eps)
            return false;
    }
    bool inside = false;
    for (size_t i = 0, j = n - 1; i < n; j = i++)
    {
        Vec2 a = pts[i];
        Vec2 b = pts[j];
        if ((a.y > p.y) != (b.y > p.y)
            && p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x)
            inside = !inside;
    }
    return inside;
}

private bool segsCrossProper2(Vec2 p0, Vec2 p1, Vec2 q0, Vec2 q1)
{
    Vec2 r = sub2(p1, p0);
    Vec2 s = sub2(q1, q0);
    double rl = sqrt(dot2(r, r));
    double sl = sqrt(dot2(s, s));
    if (rl <= 0 || sl <= 0)
        return false;
    double denom = cross2(r, s);
    if (fabs(denom) <= 1e-12 * rl * sl)
        return false;
    Vec2 qp = sub2(q0, p0);
    double t = cross2(qp, s) / denom;
    double u = cross2(qp, r) / denom;
    const double margin = 1e-9;
    if (t <= margin || t >= 1 - margin || u <= margin || u >= 1 - margin)
        return false;
    return true;
}

private bool collinearOverlapSameSide(Vec2 a0, Vec2 a1, Vec2 b0, Vec2 b1, bool ccwA, bool ccwB, double eps)
{
    Vec2 dA = sub2(a1, a0);
    Vec2 dB = sub2(b1, b0);
    double lA = sqrt(dot2(dA, dA));
    double lB = sqrt(dot2(dB, dB));
    if (lA <= eps || lB <= eps)
        return false;
    if (fabs(cross2(dA, dB)) > 1e-9 * lA * lB)
        return false;
    Vec2 w = sub2(b0, a0);
    if (fabs(cross2(dA, w)) / lA > eps)
        return false;
    Vec2 un;
    un.x = dA.x / lA;
    un.y = dA.y / lA;
    double s0 = dot2(w, un);
    Vec2 w1 = sub2(b1, a0);
    double s1 = dot2(w1, un);
    double lo = s0 < s1 ? s0 : s1;
    double hi = s0 < s1 ? s1 : s0;
    if (lo < 0)
        lo = 0;
    if (hi > lA)
        hi = lA;
    if (hi - lo <= eps)
        return false;
    bool sameDir = dot2(dA, dB) > 0;
    return (ccwA == ccwB) == sameDir;
}

private bool vertexOnEdgeSide(Vec2 v, Vec2 prev, Vec2 next, const(Vec2)* poly, size_t n, bool ccw, double eps)
{
    Vec2 pv = sub2(prev, v);
    Vec2 nv = sub2(next, v);
    double pc = cross2(pv, nv);
    if (fabs(pc) <= eps * eps && dot2(pv, nv) > 0)
        return false;
    for (size_t j = 0; j < n; ++j)
    {
        Vec2 b0 = poly[j];
        Vec2 b1 = poly[(j + 1) % n];
        Vec2 d = sub2(b1, b0);
        double l = sqrt(dot2(d, d));
        if (l <= eps)
            continue;
        Vec2 w = sub2(v, b0);
        double sd = cross2(d, w) / l;
        if (fabs(sd) > eps)
            continue;
        double t = dot2(w, d) / l;
        if (t <= eps || t >= l - eps)
            continue;
        double sp = cross2(d, sub2(prev, b0)) / l;
        double sn = cross2(d, sub2(next, b0)) / l;
        if (ccw)
        {
            if (sp > eps || sn > eps)
                return true;
        }
        else
        {
            if (sp < -eps || sn < -eps)
                return true;
        }
    }
    return false;
}

private enum maxEdgeContactParams = 256;

private bool insertContactParam(double* ts, ref size_t count, double t)
{
    if (count >= maxEdgeContactParams)
        return false;
    size_t i = count;
    while (i > 0 && ts[i - 1] > t)
    {
        ts[i] = ts[i - 1];
        --i;
    }
    ts[i] = t;
    ++count;
    return true;
}

private bool edgePassesInterior2(Vec2 p0, Vec2 p1, const(Vec2)* poly, size_t n, double eps)
{
    Vec2 d = sub2(p1, p0);
    double len = sqrt(dot2(d, d));
    if (len <= eps)
        return false;
    Vec2 un;
    un.x = d.x / len;
    un.y = d.y / len;
    ushort[maxEdgeContactParams * 2] tsBuf;
    double* ts = cast(double*) tsBuf.ptr;
    size_t count = 0;
    for (size_t j = 0; j < n; ++j)
    {
        Vec2 q0 = poly[j];
        Vec2 q1 = poly[(j + 1) % n];
        Vec2 e = sub2(q1, q0);
        double lenQ = sqrt(dot2(e, e));
        if (lenQ <= eps)
        {
            if (distPointSeg2(q0, p0, p1) <= eps)
            {
                double t = dot2(sub2(q0, p0), un) / len;
                if (t < 0)
                    t = 0;
                if (t > 1)
                    t = 1;
                if (!insertContactParam(ts, count, t))
                    return false;
            }
            continue;
        }
        Vec2 w = sub2(q0, p0);
        if (fabs(cross2(d, w)) / len > eps || fabs(cross2(d, sub2(q1, p0))) / len > eps)
        {
            double denom = cross2(d, e);
            if (fabs(denom) <= eps * len * lenQ)
                continue;
            double t = cross2(w, e) / denom;
            if (t < -eps / len || t > 1 + eps / len)
                continue;
            double u = cross2(w, d) / denom;
            if (u < -eps / lenQ || u > 1 + eps / lenQ)
                continue;
            if (t < 0)
                t = 0;
            if (t > 1)
                t = 1;
            if (!insertContactParam(ts, count, t))
                return false;
            continue;
        }
        double s0 = dot2(w, un);
        double s1 = dot2(sub2(q1, p0), un);
        double lo = s0 < s1 ? s0 : s1;
        double hi = s0 < s1 ? s1 : s0;
        double oLo = lo < 0 ? 0 : lo;
        double oHi = hi > len ? len : hi;
        if (oHi - oLo > eps)
        {
            if (!insertContactParam(ts, count, oLo / len))
                return false;
            if (!insertContactParam(ts, count, oHi / len))
                return false;
        }
        else if (oHi - oLo > -eps)
        {
            double touch = (oLo + oHi) * 0.5;
            if (!insertContactParam(ts, count, touch / len))
                return false;
        }
    }
    double paramTol = eps / len;
    double prev = 0;
    for (size_t i = 0; i < count; ++i)
    {
        if (ts[i] - prev > paramTol)
        {
            double tm = (prev + ts[i]) * 0.5;
            Vec2 mid;
            mid.x = p0.x + d.x * tm;
            mid.y = p0.y + d.y * tm;
            if (pointInPoly2Eps(mid, poly, n, eps))
                return true;
        }
        if (ts[i] > prev)
            prev = ts[i];
    }
    if (1 - prev > paramTol)
    {
        double tm = (prev + 1) * 0.5;
        Vec2 mid;
        mid.x = p0.x + d.x * tm;
        mid.y = p0.y + d.y * tm;
        if (pointInPoly2Eps(mid, poly, n, eps))
            return true;
    }
    return false;
}

bool polysOverlap2(const(Vec2)* a, size_t na, const(Vec2)* b, size_t nb)
{
    if (na < 3 || nb < 3)
        return false;
    double extA = extent2(a, na);
    double extB = extent2(b, nb);
    double ext = extA > extB ? extA : extB;
    if (ext <= 0)
        return false;
    double eps = ext * 1e-9;
    double sa = signedArea2(a, na);
    double sb = signedArea2(b, nb);
    if (fabs(sa) <= extA * extA * 1e-12 || fabs(sb) <= extB * extB * 1e-12)
        return false;
    bool ccwA = sa > 0;
    bool ccwB = sb > 0;
    for (size_t i = 0; i < na; ++i)
    {
        for (size_t j = 0; j < nb; ++j)
        {
            if (segsCrossProper2(a[i], a[(i + 1) % na], b[j], b[(j + 1) % nb]))
                return true;
            if (collinearOverlapSameSide(a[i], a[(i + 1) % na], b[j], b[(j + 1) % nb], ccwA, ccwB, eps))
                return true;
        }
        Vec2 prev = a[(i + na - 1) % na];
        Vec2 next = a[(i + 1) % na];
        if (vertexOnEdgeSide(a[i], prev, next, b, nb, ccwB, eps))
            return true;
    }
    for (size_t i = 0; i < nb; ++i)
    {
        Vec2 prev = b[(i + nb - 1) % nb];
        Vec2 next = b[(i + 1) % nb];
        if (vertexOnEdgeSide(b[i], prev, next, a, na, ccwA, eps))
            return true;
    }
    for (size_t i = 0; i < na; ++i)
    {
        if (pointInPoly2Eps(a[i], b, nb, eps))
            return true;
    }
    for (size_t i = 0; i < nb; ++i)
    {
        if (pointInPoly2Eps(b[i], a, na, eps))
            return true;
    }
    for (size_t i = 0; i < na; ++i)
    {
        if (edgePassesInterior2(a[i], a[(i + 1) % na], b, nb, eps))
            return true;
    }
    for (size_t i = 0; i < nb; ++i)
    {
        if (edgePassesInterior2(b[i], b[(i + 1) % nb], a, na, eps))
            return true;
    }
    return false;
}
