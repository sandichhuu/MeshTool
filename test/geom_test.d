module geom_test;

import core.stdc.math;
import geom;
import harness;

extern (C) int main()
{
    check("empty centroid returns origin", centroid(null, 0) == Vec3.init);
    checkNear("repro: crossing segments distance",
        segSegDist3(v3(0, 0, 0), v3(2, 0, 0), v3(1, -1, 0), v3(1, 1, 0)), 0.0, 1e-12);

    Vec2[4] rect = [Vec2(0, 0), Vec2(2, 0), Vec2(2, 1), Vec2(0, 1)];
    Vec2[4] shifted = [Vec2(1, 0), Vec2(3, 0), Vec2(3, 1), Vec2(1, 1)];
    Vec2[4] edgeTouch = [Vec2(2, 0), Vec2(4, 0), Vec2(4, 1), Vec2(2, 1)];
    Vec2[4] vertexTouch = [Vec2(2, 1), Vec2(4, 1), Vec2(4, 2), Vec2(2, 2)];
    Vec2[4] disjoint = [Vec2(5, 5), Vec2(6, 5), Vec2(6, 6), Vec2(5, 6)];

    check("repro: coincident rectangle overlaps", polysOverlap2(rect.ptr, 4, rect.ptr, 4));
    check("repro: shifted rectangle overlaps", polysOverlap2(rect.ptr, 4, shifted.ptr, 4));
    check("edge contact is not overlap", !polysOverlap2(rect.ptr, 4, edgeTouch.ptr, 4));
    check("vertex contact is not overlap", !polysOverlap2(rect.ptr, 4, vertexTouch.ptr, 4));
    check("disjoint rectangles", !polysOverlap2(rect.ptr, 4, disjoint.ptr, 4));

    Vec2[4] inner = [Vec2(0.5, 0.25), Vec2(1.5, 0.25), Vec2(1.5, 0.75), Vec2(0.5, 0.75)];
    check("contained rectangle overlaps", polysOverlap2(rect.ptr, 4, inner.ptr, 4));

    Vec2[4] reversed = [Vec2(0, 1), Vec2(2, 1), Vec2(2, 0), Vec2(0, 0)];
    check("reversed winding still overlaps", polysOverlap2(rect.ptr, 4, reversed.ptr, 4));

    Vec2[4] bigRect, bigShifted;
    Vec2[4] tinyRect, tinyShifted;
    for (int i = 0; i < 4; ++i)
    {
        bigRect[i] = Vec2(rect[i].x * 1e6, rect[i].y * 1e6);
        bigShifted[i] = Vec2(shifted[i].x * 1e6, shifted[i].y * 1e6);
        tinyRect[i] = Vec2(rect[i].x * 1e-6, rect[i].y * 1e-6);
        tinyShifted[i] = Vec2(shifted[i].x * 1e-6, shifted[i].y * 1e-6);
    }
    check("scale 1e6 coincident", polysOverlap2(bigRect.ptr, 4, bigRect.ptr, 4));
    check("scale 1e6 shifted", polysOverlap2(bigRect.ptr, 4, bigShifted.ptr, 4));
    check("scale 1e-6 coincident", polysOverlap2(tinyRect.ptr, 4, tinyRect.ptr, 4));
    check("scale 1e-6 shifted", polysOverlap2(tinyRect.ptr, 4, tinyShifted.ptr, 4));

    Vec2[4] bigEdge = [Vec2(2e6, 0), Vec2(4e6, 0), Vec2(4e6, 1e6), Vec2(2e6, 1e6)];
    check("scale 1e6 edge contact", !polysOverlap2(bigRect.ptr, 4, bigEdge.ptr, 4));

    Vec2[4] square = [Vec2(0, 0), Vec2(2, 0), Vec2(2, 2), Vec2(0, 2)];
    Vec2[3] tri = [Vec2(0, 1), Vec2(2, 1), Vec2(1, 2)];
    check("T-junction interior overlap", polysOverlap2(square.ptr, 4, tri.ptr, 3));

    Vec2[4] above = [Vec2(0, 2), Vec2(2, 2), Vec2(2, 4), Vec2(0, 4)];
    Vec2[3] triAbove = [Vec2(0, 3), Vec2(2, 3), Vec2(1, 4)];
    check("T-junction exterior contact", !polysOverlap2(square.ptr, 4, triAbove.ptr, 3));

    Vec2[4] unitSquare = [Vec2(0, 0), Vec2(1, 0), Vec2(1, 1), Vec2(0, 1)];
    Vec2[3] tinyTri = [Vec2(0.5, 0.5), Vec2(0.500001, 0.5), Vec2(0.5, 0.500001)];
    check("tiny triangle inside unit square overlaps", polysOverlap2(unitSquare.ptr, 4, tinyTri.ptr, 3));
    check("tiny triangle first still overlaps unit square", polysOverlap2(tinyTri.ptr, 3, unitSquare.ptr, 4));

    check("degenerate polygon a", !polysOverlap2(rect.ptr, 2, rect.ptr, 4));
    check("degenerate polygon b", !polysOverlap2(rect.ptr, 4, rect.ptr, 0));

    Vec2[6] hexagon = [Vec2(0, 1), Vec2(1, 0), Vec2(3, 0), Vec2(4, 1), Vec2(3, 2), Vec2(1, 2)];
    Vec2[6] hexReversed = [Vec2(1, 2), Vec2(3, 2), Vec2(4, 1), Vec2(3, 0), Vec2(1, 0), Vec2(0, 1)];
    Vec2[3] inscribedTri = [Vec2(0, 1), Vec2(3, 0), Vec2(3, 2)];
    Vec2[3] inscribedTriReversed = [Vec2(3, 2), Vec2(3, 0), Vec2(0, 1)];
    check("inscribed triangle overlaps hexagon", polysOverlap2(hexagon.ptr, 6, inscribedTri.ptr, 3));
    check("inscribed triangle first still overlaps hexagon", polysOverlap2(inscribedTri.ptr, 3, hexagon.ptr, 6));
    check("reversed hexagon with inscribed triangle overlaps", polysOverlap2(hexReversed.ptr, 6, inscribedTri.ptr, 3));
    check("reversed inscribed triangle with hexagon overlaps", polysOverlap2(inscribedTriReversed.ptr, 3, hexagon.ptr, 6));
    check("reversed hexagon and reversed triangle overlap", polysOverlap2(hexReversed.ptr, 6, inscribedTriReversed.ptr, 3));
    check("reversed triangle first with reversed hexagon overlaps", polysOverlap2(inscribedTriReversed.ptr, 3, hexReversed.ptr, 6));

    Vec2[8] concaveC = [Vec2(1, 0), Vec2(3, 0), Vec2(3, 1), Vec2(2, 1), Vec2(2, 3), Vec2(3, 3), Vec2(3, 4), Vec2(1, 4)];
    Vec2[3] concaveTri = [Vec2(3, 2), Vec2(0, 2), Vec2(1, 3)];
    check("concave outline interior chord overlaps", polysOverlap2(concaveC.ptr, 8, concaveTri.ptr, 3));
    check("concave chord triangle first still overlaps", polysOverlap2(concaveTri.ptr, 3, concaveC.ptr, 8));

    Vec2[6] concaveNotch = [Vec2(0, 0), Vec2(4, 0), Vec2(4, 3), Vec2(2, 2), Vec2(1, 3), Vec2(0, 3)];
    Vec2[6] concaveNotchReversed = [Vec2(0, 3), Vec2(1, 3), Vec2(2, 2), Vec2(4, 3), Vec2(4, 0), Vec2(0, 0)];
    Vec2[3] notchTri = [Vec2(4, 0), Vec2(2, 2), Vec2(0, 3)];
    Vec2[3] notchTriReversed = [Vec2(0, 3), Vec2(2, 2), Vec2(4, 0)];
    check("concave notch vertex chord overlaps", polysOverlap2(concaveNotch.ptr, 6, notchTri.ptr, 3));
    check("concave notch chord triangle first still overlaps", polysOverlap2(notchTri.ptr, 3, concaveNotch.ptr, 6));
    check("reversed concave notch with vertex chord overlaps", polysOverlap2(concaveNotchReversed.ptr, 6, notchTri.ptr, 3));
    check("reversed concave notch chord triangle overlaps", polysOverlap2(concaveNotch.ptr, 6, notchTriReversed.ptr, 3));

    Vec2[4] cornerShared = [Vec2(2, 1), Vec2(3, 1), Vec2(3, 2), Vec2(2, 2)];
    check("shared corner only is not overlap", !polysOverlap2(rect.ptr, 4, cornerShared.ptr, 4));
    check("shared corner only reversed is not overlap", !polysOverlap2(cornerShared.ptr, 4, rect.ptr, 4));

    Vec2[4] stacked = [Vec2(0, 1), Vec2(2, 1), Vec2(2, 2), Vec2(0, 2)];
    check("shared edge with disjoint interiors is not overlap", !polysOverlap2(rect.ptr, 4, stacked.ptr, 4));
    check("shared edge with disjoint interiors reversed is not overlap", !polysOverlap2(stacked.ptr, 4, rect.ptr, 4));

    check("identical polygons overlap", polysOverlap2(hexagon.ptr, 6, hexagon.ptr, 6));
    check("identical reversed polygons overlap", polysOverlap2(hexReversed.ptr, 6, hexReversed.ptr, 6));

    checkNear("degenerate point on segment",
        segSegDist3(v3(1, 1, 0), v3(1, 1, 0), v3(1, -1, 0), v3(1, 1, 0)), 0.0, 1e-12);
    checkNear("two distinct points",
        segSegDist3(v3(0, 0, 0), v3(0, 0, 0), v3(3, 4, 0), v3(3, 4, 0)), 5.0, 1e-12);
    checkNear("point to segment",
        segSegDist3(v3(0, 0, 0), v3(0, 0, 0), v3(0, 5, 0), v3(2, 5, 0)), 5.0, 1e-12);
    checkNear("point beyond segment end",
        segSegDist3(v3(3, 5, 0), v3(3, 5, 0), v3(0, 5, 0), v3(2, 5, 0)), 1.0, 1e-12);
    checkNear("collinear overlap",
        segSegDist3(v3(0, 0, 0), v3(1, 0, 0), v3(2, 0, 0), v3(3, 0, 0)), 1.0, 1e-12);
    checkNear("collinear gap",
        segSegDist3(v3(0, 0, 0), v3(1, 0, 0), v3(5, 0, 0), v3(6, 0, 0)), 4.0, 1e-12);
    checkNear("parallel overlapping projections",
        segSegDist3(v3(0, 0, 0), v3(4, 0, 0), v3(1, 1, 0), v3(2, 1, 0)), 1.0, 1e-12);
    checkNear("parallel offset with gap",
        segSegDist3(v3(0, 0, 0), v3(1, 0, 0), v3(5, 1, 0), v3(6, 1, 0)), sqrt(17.0), 1e-12);
    checkNear("crossing at large scale",
        segSegDist3(v3(0, 0, 0), v3(1e6, 0, 0), v3(0.5e6, -1e6, 0), v3(0.5e6, 1e6, 0)), 0.0, 1e-6);
    checkNear("crossing at small scale",
        segSegDist3(v3(0, 0, 0), v3(1e-6, 0, 0), v3(0.5e-6, -1e-6, 0), v3(0.5e-6, 1e-6, 0)), 0.0, 1e-12);
    checkNear("skew segments",
        segSegDist3(v3(0, 0, 0), v3(1, 1, 0), v3(0, 2, 0), v3(2, 0, 0)), 0.0, 1e-12);
    checkNear("skew separated",
        segSegDist3(v3(0, 0, 0), v3(0, 1, 0), v3(2, 0, 0), v3(3, 0, 0)), 2.0, 1e-12);

    checkNear("nearly parallel crossing",
        segSegDist3(v3(0, 0, 0), v3(1000, 0, 0), v3(0, -0.00005, 0), v3(1000, 0.00005, 0)), 0.0, 1e-9);
    checkNear("nearly parallel crossing offset in Z",
        segSegDist3(v3(0, 0, 0), v3(1000, 0, 0), v3(0, -0.00005, 0.001), v3(1000, 0.00005, 0.001)), 0.001, 1e-9);

    checkNear("repro: reversed overlap distance",
        segSegDist3(v3(0, 0, 0), v3(1, 0, 0), v3(2, 0, 0), v3(0, 0, 0)), 0.0, 1e-12);
    checkNear("repro: reversed overlap swapped",
        segSegDist3(v3(2, 0, 0), v3(0, 0, 0), v3(0, 0, 0), v3(1, 0, 0)), 0.0, 1e-12);
    checkNear("repro: reversed overlap both reversed",
        segSegDist3(v3(1, 0, 0), v3(0, 0, 0), v3(0, 0, 0), v3(1, 0, 0)), 0.0, 1e-12);
    checkNear("anti-parallel gap",
        segSegDist3(v3(0, 0, 0), v3(1, 0, 0), v3(5, 0, 0), v3(3, 0, 0)), 2.0, 1e-12);
    checkNear("anti-parallel gap swapped",
        segSegDist3(v3(5, 0, 0), v3(3, 0, 0), v3(0, 0, 0), v3(1, 0, 0)), 2.0, 1e-12);
    checkNear("anti-parallel offset gap",
        segSegDist3(v3(0, 0, 0), v3(1, 0, 0), v3(6, 1, 0), v3(5, 1, 0)), sqrt(17.0), 1e-12);
    checkNear("parallel reversed overlap offset",
        segSegDist3(v3(0, 0, 0), v3(4, 0, 0), v3(2, 1, 0), v3(1, 1, 0)), 1.0, 1e-12);
    checkNear("anti-parallel contained",
        segSegDist3(v3(0, 0, 0), v3(10, 0, 0), v3(2, 0, 0), v3(5, 0, 0)), 0.0, 1e-12);
    checkNear("anti-parallel contained reversed",
        segSegDist3(v3(2, 0, 0), v3(5, 0, 0), v3(10, 0, 0), v3(0, 0, 0)), 0.0, 1e-12);

    Vec3[3] originTri = [v3(0, 0, 0), v3(1, 0, 0), v3(0, 1, 0)];
    checkNear("origin triangle area", polyArea(originTri.ptr, 3), 0.5, 1e-12);
    Vec3 originNormal = newell(originTri.ptr, 3);
    checkNear("origin triangle normal x", originNormal.x, 0.0, 1e-12);
    checkNear("origin triangle normal y", originNormal.y, 0.0, 1e-12);
    checkNear("origin triangle normal z", originNormal.z, 1.0, 1e-12);

    double largeOffset = 4503599627370496.0;
    Vec3[3] translatedTri = [v3(0, largeOffset, 0), v3(1, largeOffset, 0), v3(0, largeOffset + 1, 0)];
    checkNear("translated triangle area", polyArea(translatedTri.ptr, 3), 0.5, 1e-12);
    Vec3 translatedNormal = newell(translatedTri.ptr, 3);
    checkNear("translated triangle normal x", translatedNormal.x, 0.0, 1e-12);
    checkNear("translated triangle normal y", translatedNormal.y, 0.0, 1e-12);
    checkNear("translated triangle normal z", translatedNormal.z, 1.0, 1e-12);

    Vec3[3] translatedReversed = [v3(0, largeOffset, 0), v3(0, largeOffset + 1, 0), v3(1, largeOffset, 0)];
    checkNear("translated reversed triangle area", polyArea(translatedReversed.ptr, 3), 0.5, 1e-12);
    Vec3 translatedReversedNormal = newell(translatedReversed.ptr, 3);
    checkNear("translated reversed triangle normal x", translatedReversedNormal.x, 0.0, 1e-12);
    checkNear("translated reversed triangle normal y", translatedReversedNormal.y, 0.0, 1e-12);
    checkNear("translated reversed triangle normal z", translatedReversedNormal.z, -1.0, 1e-12);

    Vec3[3] collinear = [v3(0, largeOffset, 0), v3(1, largeOffset, 0), v3(2, largeOffset, 0)];
    checkNear("collinear translated triangle area", polyArea(collinear.ptr, 3), 0.0, 1e-12);

    Vec3 hugeAxis = v3(1e200, 0, 0);
    double hugeAxisLen = vLen(hugeAxis);
    check("vLen huge component finite", cast(bool) isfinite(hugeAxisLen));
    check("vLen huge component relative error",
        fabs(hugeAxisLen - 1e200) / 1e200 <= 1e-12);
    Vec3 hugeAxisNorm = vNorm(hugeAxis);
    checkNear("vNorm huge component x", hugeAxisNorm.x, 1.0, 1e-12);
    checkNear("vNorm huge component y", hugeAxisNorm.y, 0.0, 1e-12);
    checkNear("vNorm huge component z", hugeAxisNorm.z, 0.0, 1e-12);

    Vec3 tinyAxis = v3(1e-200, 0, 0);
    double tinyAxisLen = vLen(tinyAxis);
    check("vLen tiny component finite", cast(bool) isfinite(tinyAxisLen));
    check("vLen tiny component relative error",
        fabs(tinyAxisLen - 1e-200) / 1e-200 <= 1e-12);
    Vec3 tinyAxisNorm = vNorm(tinyAxis);
    checkNear("vNorm tiny component x", tinyAxisNorm.x, 1.0, 1e-12);
    checkNear("vNorm tiny component y", tinyAxisNorm.y, 0.0, 1e-12);
    checkNear("vNorm tiny component z", tinyAxisNorm.z, 0.0, 1e-12);

    Vec3 mixedHuge = v3(3e200, 4e200, 0);
    double mixedHugeLen = vLen(mixedHuge);
    check("vLen mixed huge component relative error",
        fabs(mixedHugeLen - 5e200) / 5e200 <= 1e-12);
    Vec3 mixedHugeNorm = vNorm(mixedHuge);
    checkNear("vNorm mixed huge component x", mixedHugeNorm.x, 0.6, 1e-12);
    checkNear("vNorm mixed huge component y", mixedHugeNorm.y, 0.8, 1e-12);
    checkNear("vNorm mixed huge component z", mixedHugeNorm.z, 0.0, 1e-12);

    Vec3 zeroNorm = vNorm(v3(0, 0, 0));
    check("zero vector still normalizes to zero",
        zeroNorm.x == 0 && zeroNorm.y == 0 && zeroNorm.z == 0);
    Vec3 belowCutoffNorm = vNorm(v3(1e-310, 0, 0));
    check("length below cutoff still normalizes to zero",
        belowCutoffNorm.x == 0 && belowCutoffNorm.y == 0 && belowCutoffNorm.z == 0);

    Vec3[3] hugeRightTri = [v3(0, 0, 0), v3(1e100, 0, 0), v3(0, 1e100, 0)];
    double hugeTriArea = polyArea(hugeRightTri.ptr, 3);
    check("polyArea huge triangle finite", cast(bool) isfinite(hugeTriArea));
    check("polyArea huge triangle relative error",
        fabs(hugeTriArea - 5e199) / 5e199 <= 1e-9);

    return report("geom_test");
}
