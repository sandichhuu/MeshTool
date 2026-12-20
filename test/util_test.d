module util_test;

import core.stdc.string;
import core.stdc.stdlib;
import util;
import harness;

extern (C) int _chdir(const(char)* path);
extern (C) int CreateDirectoryW(const(ushort)* pathName, void* lpSecurityAttributes);
extern (C) int RemoveDirectoryW(const(ushort)* pathName);
extern (C) int MultiByteToWideChar(uint codePage, uint flags, const(char)* mbStr, int cbMultiByte, ushort* wideStr, int cchWideChar);

private void mkFile(string name, string content)
{
    writeFile(name, cast(const(ubyte)*) content.ptr, content.length);
}

private string joinParts(string first, string second)
{
    Str s;
    s.add(first);
    s.add(second);
    return s.str();
}

private ushort* toWide(string s)
{
    int n = MultiByteToWideChar(65001, 0, cast(const(char)*) s.ptr, cast(int) s.length, null, 0);
    if (n <= 0)
        return null;
    ushort* buf = cast(ushort*) malloc((cast(size_t) n + 1) * ushort.sizeof);
    if (buf is null)
        return null;
    MultiByteToWideChar(65001, 0, cast(const(char)*) s.ptr, cast(int) s.length, buf, n);
    buf[n] = 0;
    return buf;
}

private bool makeDir(string path)
{
    ushort* wp = toWide(path);
    if (wp is null)
        return false;
    int ok = CreateDirectoryW(wp, null);
    free(wp);
    return ok != 0 || fileExists(path);
}

private bool removeDir(string path)
{
    ushort* wp = toWide(path);
    if (wp is null)
        return false;
    int ok = RemoveDirectoryW(wp);
    free(wp);
    return ok != 0;
}

private int eqBytes(ubyte* a, string lit)
{
    if (a is null)
        return -1;
    for (size_t i = 0; i < lit.length; ++i)
    {
        if (a[i] != cast(ubyte) lit[i])
            return cast(int)(a[i]) - cast(int)(lit[i]);
    }
    return 0;
}

extern (C) int main()
{
    checkStr("normalize: dotdot at root", normalizePath("C:\\..\\a"), "C:\\a");
    checkStr("normalize: leading dotdot kept", normalizePath("..\\a"), "..\\a");
    checkStr("normalize: middle dotdot", normalizePath("a\\b\\..\\c"), "a\\c");
    checkStr("normalize: current dir", normalizePath("a\\b\\.\\c"), "a\\b\\c");
    checkStr("normalize: duplicate separators", normalizePath("a\\\\b"), "a\\b");
    checkStr("normalize: trailing separator", normalizePath("a\\"), "a");
    checkStr("normalize: forward slash", normalizePath("a/b/c"), "a\\b\\c");
    checkStr("normalize: UNC", normalizePath("\\\\srv\\share\\x"), "\\\\srv\\share\\x");
    checkStr("normalize: UNC dotdot clamps at share", normalizePath("\\\\host\\share\\..\\art.png"),
        "\\\\host\\share\\art.png");
    checkStr("normalize: UNC forward slashes", normalizePath("//host/share/art.png"),
        "\\\\host\\share\\art.png");
    checkStr("normalize: UNC inner dotdot", normalizePath("\\\\host\\share\\a\\b\\..\\c.png"),
        "\\\\host\\share\\a\\c.png");
    checkStr("normalize: UNC forward slash dotdot", normalizePath("//host/share/a/../../b.png"),
        "\\\\host\\share\\b.png");
    checkStr("normalize: UNC deep dotdot clamps", normalizePath("\\\\host\\share\\a\\..\\..\\..\\b.png"),
        "\\\\host\\share\\b.png");
    checkStr("normalize: empty", normalizePath(""), ".");
    checkStr("normalize: drive root", normalizePath("C:\\"), "C:\\");
    checkStr("normalize: dots only", normalizePath("..\\.."), "..\\..");

    checkStr("relPath: parent hop", relPath("C:\\proj", "C:\\proj\\..\\other\\tex.png"),
        "..\\other\\tex.png");
    checkStr("relPath: same dir", relPath("C:\\a\\b", "C:\\a\\b\\c"), "c");
    checkStr("relPath: up one", relPath("C:\\a\\b", "C:\\a"), "..");
    checkStr("relPath: different drive", relPath("C:\\a", "D:\\b"), "D:\\b");
    checkStr("relPath: relative source", relPath("rel", "C:\\a"), "C:\\a");
    checkStr("relPath: mixed styles", relPath("C:\\a", "\\b"), "\\b");
    checkStr("relPath: same path", relPath("C:\\a", "C:\\a"), ".");
    checkStr("relPath: UNC same share", relPath("\\\\host\\a\\models", "\\\\host\\a\\other\\tex.png"),
        "..\\other\\tex.png");
    checkStr("relPath: UNC different share", relPath("\\\\host\\a\\models", "\\\\host\\b\\color.png"),
        "\\\\host\\b\\color.png");
    checkStr("relPath: UNC different server", relPath("\\\\host1\\a", "\\\\host2\\a"), "\\\\host2\\a");
    checkStr("relPath: UNC server case", relPath("\\\\HOST\\a\\x", "\\\\host\\a\\y"), "..\\y");

    string cwd0 = absPath(".");
    Str driveS;
    driveS.add(cwd0[0 .. 2]);
    string drive = driveS.str();
    char other = 'A';
    for (char c = 'A'; c <= 'Z'; ++c)
    {
        if (c != cwd0[0])
        {
            other = c;
            break;
        }
    }
    Str artS;
    artS.add(cwd0);
    artS.addc('\\');
    artS.add("rr_art");
    string artDir = artS.str();
    Str projS;
    projS.add(cwd0);
    projS.addc('\\');
    projS.add("rr_proj");
    string projDir = projS.str();
    Str rootS;
    rootS.add(drive);
    rootS.addc('\\');
    string driveRoot = rootS.str();
    Str artTexS;
    artTexS.add(artDir);
    artTexS.addc('\\');
    artTexS.add("paint.png");
    string artTex = artTexS.str();
    Str driveTexS;
    driveTexS.add(drive);
    driveTexS.add("paint.png");
    string driveTex = driveTexS.str();
    Str driveProjS;
    driveProjS.add(drive);
    driveProjS.add("rr_proj");
    string driveProj = driveProjS.str();
    Str otherTexS;
    otherTexS.addc(other);
    otherTexS.addc(':');
    otherTexS.add("b.png");
    string otherTex = otherTexS.str();
    Str otherRootS;
    otherRootS.addc(other);
    otherRootS.addc(':');
    otherRootS.addc('\\');
    otherRootS.add("a");
    string otherRoot = otherRootS.str();
    Str driveXS;
    driveXS.add(drive);
    driveXS.add("x.png");
    string driveX = driveXS.str();
    Str wantAStr;
    wantAStr.add("..");
    wantAStr.addc('\\');
    wantAStr.add("rr_art");
    wantAStr.addc('\\');
    wantAStr.add("paint.png");
    string wantA = wantAStr.str();
    check("drive: make art dir", makeDir(artDir));
    check("drive: make proj dir", makeDir(projDir));
    check("drive: chdir to art dir", _chdir(cast(const(char)*) artDir.ptr) == 0);
    checkStr("absPath: drive-relative uses drive cwd", absPath(driveTex), artTex);
    checkStr("absPath: bare drive uses drive cwd", absPath(drive), artDir);
    checkStr("relPath: bare drive source", relPath(drive, artTex), "paint.png");
    string relA = relPath(projDir, driveTex);
    checkStr("relPath: rooted project with drive-relative target", relA, wantA);
    check("drive: chdir to project dir", _chdir(cast(const(char)*) projDir.ptr) == 0);
    checkStr("relPath: drive-relative target round trip", absPath(relA), artTex);
    check("drive: chdir back to cwd", _chdir(cast(const(char)*) cwd0.ptr) == 0);
    check("drive: chdir to art dir again", _chdir(cast(const(char)*) artDir.ptr) == 0);
    string relC = relPath(driveRoot, driveTex);
    checkStr("relPath: drive-root project with drive-relative target", relC, artTex[3 .. artTex.length]);
    check("drive: chdir to drive root", _chdir(cast(const(char)*) driveRoot.ptr) == 0);
    checkStr("relPath: drive-root project round trip", absPath(relC), artTex);
    check("drive: chdir back to cwd", _chdir(cast(const(char)*) cwd0.ptr) == 0);
    string relB = relPath(driveProj, artTex);
    checkStr("relPath: drive-relative source with rooted target", relB, wantA);
    check("drive: chdir to project dir again", _chdir(cast(const(char)*) projDir.ptr) == 0);
    checkStr("relPath: drive-relative source round trip", absPath(relB), artTex);
    check("drive: chdir back to cwd", _chdir(cast(const(char)*) cwd0.ptr) == 0);
    checkStr("relPath: drive-relative target on other drive kept",
        relPath(cwd0, otherTex), otherTex);
    checkStr("relPath: rooted source on other drive", relPath(otherRoot, cwd0), cwd0);
    checkStr("relPath: UNC project with drive-relative target",
        relPath("\\\\host\\share\\models", driveX), driveX);
    check("drive: remove proj dir", removeDir(projDir));
    check("drive: remove art dir", removeDir(artDir));

    Str tbProjS;
    tbProjS.add(cwd0);
    tbProjS.addc('\\');
    tbProjS.add("tb_proj");
    string tbProj = tbProjS.str();
    Str tbArtS;
    tbArtS.add(cwd0);
    tbArtS.addc('\\');
    tbArtS.add("tb_art");
    string tbArt = tbArtS.str();
    Str tbTexS;
    tbTexS.add(tbArt);
    tbTexS.addc('\\');
    tbTexS.add("paint.png");
    string tbTex = tbTexS.str();
    Str tbOtherS;
    tbOtherS.addc(other);
    tbOtherS.addc(':');
    tbOtherS.add("\\tb_models");
    string tbOtherProj = tbOtherS.str();
    check("bind: make proj dir", makeDir(tbProj));
    check("bind: make art dir", makeDir(tbArt));
    mkFile(tbTex, "bindimg");

    Str tbNulS;
    tbNulS.add(tbTex);
    tbNulS.addc('\0');
    tbNulS.add("x");
    string tbNulTarget = tbNulS.str();
    string bound = null;
    bool boundAbs = false;
    check("bind: empty project fails", !bindTexturePath("", tbTex, &bound, &boundAbs));
    check("bind: empty target fails", !bindTexturePath(tbProj, "", &bound, &boundAbs));
    check("bind: nul target fails", !bindTexturePath(tbProj, tbNulTarget, &bound, &boundAbs));

    check("bind: relative inputs resolve", bindTexturePath("tb_proj", "tb_art\\paint.png", &bound, &boundAbs));
    checkStr("bind: relative inputs stored", bound, "..\\tb_art\\paint.png");
    check("bind: relative inputs not absolute", !boundAbs);
    check("bind: chdir to project dir", _chdir(cast(const(char)*) tbProj.ptr) == 0);
    checkStr("bind: stored resolves from project", absPath(bound), tbTex);
    check("bind: image reachable from project", fileExists(bound));
    check("bind: chdir back", _chdir(cast(const(char)*) cwd0.ptr) == 0);

    check("bind: different project drive resolves", bindTexturePath(tbOtherProj, driveTex, &bound, &boundAbs));
    checkStr("bind: different drive stores absolute target", bound, absPath(driveTex));
    check("bind: different drive absolute flag", boundAbs);

    check("bind: unc project resolves", bindTexturePath("\\\\tbhost\\tbshare\\models", tbTex, &bound, &boundAbs));
    checkStr("bind: unc project stores local target", bound, tbTex);
    check("bind: unc project absolute flag", boundAbs);

    check("bind: same share resolves", bindTexturePath("\\\\tbhost\\tbshare\\models",
        "\\\\tbhost\\tbshare\\art\\paint.png", &bound, &boundAbs));
    checkStr("bind: same share stored", bound, "..\\art\\paint.png");
    check("bind: same share not absolute", !boundAbs);

    check("bind: different share resolves", bindTexturePath("\\\\tbhost\\tbshare\\models",
        "\\\\tbhost\\other\\art\\paint.png", &bound, &boundAbs));
    checkStr("bind: different share stored", bound, "\\\\tbhost\\other\\art\\paint.png");
    check("bind: different share absolute flag", boundAbs);

    check("root bind: working directory is not root", cwd0.length > 3 && cwd0[2] == '\\');
    Str rootSceneS;
    rootSceneS.add(drive);
    rootSceneS.add("\\rt_root_scene.mesh");
    string rootScene = rootSceneS.str();
    Str rootTexS;
    rootTexS.add(drive);
    rootTexS.add("\\rt_root_color.png");
    string rootTex = rootTexS.str();
    string rootDir = dirName(rootScene);
    checkStr("root bind: drive root dir", rootDir, joinParts(drive, "\\"));
    string rootStored = null;
    bool rootAbs = false;
    check("root bind: drive root texture bound", bindTexturePath(rootDir, rootTex, &rootStored, &rootAbs));
    checkStr("root bind: drive root stored", rootStored, "rt_root_color.png");
    check("root bind: drive root not absolute", !rootAbs);
    checkStr("root bind: drive root round trip", absPath(joinParts(rootDir, rootStored)), absPath(rootTex));

    Str rootedSceneS;
    rootedSceneS.addc('\\');
    rootedSceneS.add("rt_rooted_scene.mesh");
    string rootedScene = rootedSceneS.str();
    Str rootedTexS;
    rootedTexS.addc('\\');
    rootedTexS.add("rt_rooted_color.png");
    string rootedTex = rootedTexS.str();
    string rootedDir = dirName(rootedScene);
    checkStr("root bind: rooted dir", rootedDir, "\\");
    string rootedStored = null;
    bool rootedAbs = false;
    check("root bind: rooted texture bound", bindTexturePath(rootedDir, rootedTex, &rootedStored, &rootedAbs));
    checkStr("root bind: rooted stored", rootedStored, "rt_rooted_color.png");
    check("root bind: rooted not absolute", !rootedAbs);
    checkStr("root bind: rooted round trip", absPath(joinParts(rootedDir, rootedStored)), absPath(rootedTex));

    Str slashSceneS;
    slashSceneS.add(drive);
    slashSceneS.add("/rt_slash_scene.mesh");
    string slashScene = slashSceneS.str();
    Str slashTexS;
    slashTexS.add(drive);
    slashTexS.add("/rt_slash_color.png");
    string slashTex = slashTexS.str();
    string slashDir = dirName(slashScene);
    checkStr("root bind: forward slash dir", slashDir, joinParts(drive, "/"));
    string slashStored = null;
    bool slashAbs = false;
    check("root bind: forward slash texture bound", bindTexturePath(slashDir, slashTex, &slashStored, &slashAbs));
    checkStr("root bind: forward slash stored", slashStored, "rt_slash_color.png");
    check("root bind: forward slash not absolute", !slashAbs);
    checkStr("root bind: forward slash round trip", absPath(joinParts(slashDir, slashStored)), absPath(slashTex));

    deleteFile(tbTex);
    check("bind: remove proj dir", removeDir(tbProj));
    check("bind: remove art dir", removeDir(tbArt));

    uint id;
    check("parseId: 1", parseId("1", &id) && id == 1);
    check("parseId: 42", parseId("42", &id) && id == 42);
    check("parseId: trimmed", parseId(" 7 ", &id) && id == 7);
    check("parseId: uint max", parseId("4294967295", &id) && id == 4294967295);
    check("parseId: over uint max", !parseId("4294967296", &id));
    check("parseId: zero", !parseId("0", &id));
    check("parseId: negative", !parseId("-1", &id));
    check("parseId: letters", !parseId("abc", &id));
    check("parseId: exponent", !parseId("1e5", &id));
    check("parseId: too long", !parseId("1234567890123", &id));
    check("parseId: empty", !parseId("", &id));

    double d;
    check("parseDouble: 0.5", parseDouble("0.5", &d) && d == 0.5);
    check("parseDouble: trimmed", parseDouble(" 3 ", &d) && d == 3);
    check("parseDouble: 1e5", parseDouble("1e5", &d) && d == 100000);
    check("parseDouble: -2.25", parseDouble("-2.25", &d) && d == -2.25);
    check("parseDouble: overflow", !parseDouble("1e999", &d));
    check("parseDouble: junk", !parseDouble("abc", &d));
    check("parseDouble: trailing junk", !parseDouble("1.5x", &d));
    check("parseDouble: empty", !parseDouble("", &d));
    check("parseDouble: too long", !parseDouble("0.12345678901234567890123456789012345678901234567890123456789012", &d));

    double[3] vec = [0, 0, 0];
    check("parseVec: three", parseVec("1,2.5,-3", vec.ptr, 3)
        && vec[0] == 1 && vec[1] == 2.5 && vec[2] == -3);
    check("parseVec: too few", !parseVec("1,2", vec.ptr, 3));
    check("parseVec: too many", !parseVec("1,2,3,4", vec.ptr, 3));
    check("parseVec: junk", !parseVec("1,x,3", vec.ptr, 3));

    string id1 = newProjectId();
    string id2 = newProjectId();
    check("id length", id1.length == 16);
    bool hexOk = true;
    for (size_t i = 0; i < id1.length; ++i)
    {
        char c = id1[i];
        if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')))
            hexOk = false;
    }
    check("id hex", hexOk);
    check("ids distinct", id1 != id2);
    ulong r = rngNext();
    check("rng nonzero", r != 0);

    checkStr("dirName: nested", dirName("C:\\a\\b.txt"), "C:\\a");
    checkStr("dirName: nested forward slash", dirName("C:/a/b.txt"), "C:/a");
    checkStr("dirName: bare", dirName("b.txt"), "");
    checkStr("dirName: drive root", dirName("C:\\b.txt"), "C:\\");
    checkStr("dirName: drive root forward slash", dirName("C:/b.txt"), "C:/");
    checkStr("dirName: rooted bare", dirName("\\b.txt"), "\\");
    checkStr("dirName: rooted bare forward slash", dirName("/b.txt"), "/");
    checkStr("dirName: rooted nested", dirName("\\a\\b.txt"), "\\a");
    checkStr("normalize: drive relative kept", normalizePath("C:file"), "C:file");
    checkStr("normalize: bare drive", normalizePath("C:"), "C:");
    checkStr("normalize: drive relative dotdot", normalizePath("C:..\\a"), "C:..\\a");
    checkStr("join: root prefix with separator", normalizePath("C:" ~ "\\" ~ "color.png"), "C:\\color.png");
    checkStr("join: root prefix without separator", normalizePath("C:color.png"), "C:color.png");
    checkStr("baseName", baseName("C:\\a\\b.txt"), "b.txt");
    checkStr("baseName: bare", baseName("b.txt"), "b.txt");
    checkStr("extOf", extOf("C:\\a\\b.txt"), ".txt");
    checkStr("extOf: none", extOf("noext"), "");
    checkStr("changeExt", changeExt("C:\\a\\b.txt", ".glb"), "C:\\a\\b.glb");
    checkStr("changeExt: none", changeExt("noext", ".glb"), "noext.glb");

    string ap = absPath("C:\\a\\b");
    checkStr("absPath: drive", ap, "C:\\a\\b");
    string ap2 = absPath("rel");
    check("absPath: rooted", ap2.length >= 3 && ap2[1] == ':');

    check("strCaseCmp: equal", strCaseCmp("ABC", "abc") == 0);
    check("strCaseCmp: less", strCaseCmp("a", "b") < 0);
    check("strCaseCmp: greater", strCaseCmp("ab", "a") > 0);
    checkStr("toLower", toLower("AbC!"), "abc!");
    checkStr("trim", trim("  a\t\r\n"), "a");

    Str s;
    s.add("hello");
    checkStr("Str.add", s.str(), "hello");
    s.addc(' ');
    s.addInt(42);
    checkStr("Str.addInt", s.str(), "hello 42");
    Str s2;
    s2.addInt(4294967296);
    checkStr("Str.addInt 64-bit", s2.str(), "4294967296");
    Str s3;
    s3.addInt(long.min);
    checkStr("Str.addInt long min", s3.str(), "-9223372036854775808");
    Str s4;
    s4.addInt(0);
    checkStr("Str.addInt zero", s4.str(), "0");

    Arr!int a;
    a.add(10);
    a.add(20);
    a.add(30);
    check("Arr index", a[0] == 10 && a[1] == 20 && a[2] == 30);
    check("Arr len", a.len == 3);
    a.dispose();
    check("Arr disposed", a.len == 0);

    char[1] can0 = ['?'];
    int n0 = fmtReal(0.0, can0.ptr, 0);
    check("fmtReal cap 0", n0 == 0 && can0[0] == '?');
    char[2] can1 = ['?', '?'];
    int n1 = fmtReal(0.0, can1.ptr, 1);
    check("fmtReal cap 1", n1 == 1 && can1[0] == '0' && can1[1] == '?');
    char[3] can2 = ['?', '?', '?'];
    int n2 = fmtReal(0.0, can2.ptr, 2);
    check("fmtReal cap 2", n2 == 1 && can2[0] == '0' && can2[1] == 0 && can2[2] == '?');
    char[64] can3;
    int n3 = fmtReal(0.0, can3.ptr, 64);
    check("fmtReal zero large cap", n3 == 1 && can3[0] == '0' && can3[1] == 0);
    int n4 = fmtReal(2.5, can3.ptr, 64);
    check("fmtReal 2.5", n4 == 3 && can3[0] == '2' && can3[1] == '.' && can3[2] == '5' && can3[3] == 0);

    mkFile("wtest.bin", "roundtrip");
    check("writeFile", fileExists("wtest.bin"));
    Bytes rb;
    check("readFile", readFile("wtest.bin", &rb));
    check("readFile content", rb.len == 9 && eqBytes(rb.data, "roundtrip") == 0);
    check("deleteFile", deleteFile("wtest.bin"));
    check("file gone", !fileExists("wtest.bin"));
    Bytes rb2;
    check("readFile missing", !readFile("wtest.bin", &rb2));

    mkFile("areplace.bin", "moved");
    check("atomicReplace", atomicReplace("areplace.bin", "atarget.bin"));
    check("atomicReplace: old gone", !fileExists("areplace.bin"));
    check("atomicReplace: new there", fileExists("atarget.bin"));
    Bytes rb3;
    check("atomicReplace content", readFile("atarget.bin", &rb3)
        && rb3.len == 5 && eqBytes(rb3.data, "moved") == 0);
    deleteFile("atarget.bin");

    mkFile("locktest.bin.lock", "stale");
    check("stale lock recovered", lockProject("locktest.bin"));
    check("reject trailing dot alias", !lockProject("locktest.bin."));
    check("reject trailing space alias", !lockProject("locktest.bin "));
    check("lock is exclusive", !lockProject("locktest.bin"));
    unlockProject(".\\locktest.bin");
    check("lock file removed", !fileExists("locktest.bin.lock"));
    check("relock via create", lockProject("locktest.bin"));
    unlockProject("locktest.bin");

    mkFile("nul_sentinel.bin", "sentinel");
    check("NUL: exists rejected", !fileExists("nul_sentinel.bin\0.xyz"));
    Bytes nb;
    check("NUL: read rejected", !readFile("nul_sentinel.bin\0.xyz", &nb));
    check("NUL: write rejected", !writeFile("nul_sentinel.bin\0.out", cast(const(ubyte)*) "x".ptr, 1));
    check("NUL: delete rejected", !deleteFile("nul_sentinel.bin\0.xyz"));
    check("NUL: replace src rejected", !atomicReplace("nul_sentinel.bin\0.src", "nul_sentinel.bin"));
    check("NUL: replace dst rejected", !atomicReplace("nul_sentinel.bin", "nul_sentinel.bin\0.dst"));
    Bytes sb;
    check("NUL: sentinel intact", readFile("nul_sentinel.bin", &sb)
        && sb.len == 8 && eqBytes(sb.data, "sentinel") == 0);
    deleteFile("nul_sentinel.bin");

    mkFile("rt_scene.mesh", "{}");
    mkFile("rt_color.png", "pngdata");
    string cwd = absPath(".");
    Str sceneS;
    sceneS.add(cwd);
    sceneS.addc('\\');
    sceneS.add("rt_scene.mesh");
    string scene = sceneS.str();
    string texDir = dirName(scene);
    checkStr("roundtrip: scene dir", texDir, cwd);
    Str texS;
    texS.add(texDir);
    texS.addc('\\');
    texS.add("rt_color.png");
    string tex = texS.str();
    check("roundtrip: chdir away", _chdir(cast(const(char)*) cwd.ptr) == 0);
    check("roundtrip: texture found", fileExists(tex));
    Bytes rt;
    check("roundtrip: texture content", readFile(tex, &rt)
        && rt.len == 7 && eqBytes(rt.data, "pngdata") == 0);
    check("roundtrip: chdir back", _chdir(cast(const(char)*) cwd.ptr) == 0);
    deleteFile("rt_scene.mesh");
    deleteFile("rt_color.png");

    return report("util_test");
}
