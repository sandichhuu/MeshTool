module cli;
import model, atlas, formats, preview;
import core.sys.windows.windows : GetCommandLineW, LocalFree, ExitProcess;

extern(Windows) ushort** CommandLineToArgvW(const(ushort)* line,int* count);
extern(Windows) int SetConsoleCtrlHandler(int function(uint) handler,int add);

__gshared string[] args;

bool flag(string name)
{
    foreach(ref arg;args) if(arg==name){
        arg=null;
        return true;
    }
    return false;
}

string option(string name,string fallback=null)
{
    foreach(i,ref arg;args) if(arg==name){
        if(i+1>=args.length || !args[i+1].length) fail("EXPECTED_VALUE",2);
        auto value=args[i+1];
        if(value.length>=2 && value[0..2]=="--") fail("EXPECTED_VALUE",2);
        arg=args[i+1]=null;
        return value;
    }
    if(fallback is null) fail("MISSING_OPTION",2);
    return fallback;
}

string positional()
{
    foreach(ref arg;args) if(arg.length){
        if(arg[0]=='-') break;
        auto value=arg;
        arg=null;
        return value;
    }
    fail("MISSING_ARGUMENT",2);
    return null;
}

void finishArgs()
{
    foreach(arg;args) if(arg.length) fail("UNEXPECTED_ARGUMENT",2);
}

uint natural(string name,string fallback=null)
{
    uint n;
    if(!parseId(option(name,fallback),&n)) fail("INVALID_INTEGER",2);
    return n;
}

double scalar(string name)
{
    double n;
    if(!parseDouble(option(name),&n)||!isfinite(n)) fail("INVALID_NUMBER",2);
    return n;
}

Vec3 triple(string name,string fallback=null)
{
    double[3] p=void;
    if(!parseVec(option(name,fallback),p.ptr,3)) fail("INVALID_VECTOR",2);
    return v3(p[0],p[1],p[2]);
}

Arr!uint ids(string name)
{
    auto s=option(name);
    Arr!uint list;
    size_t start;
    foreach(i;0..s.length+1){
        if(i<s.length && s[i]!=',') continue;
        uint id;
        if(!parseId(s[start..i],&id)) fail("INVALID_ID",2);
        list.add(id);
        start=i+1;
    }
    return list;
}

void selectElements(bool deleting)
{
    if(!deleting && flag("--all")){
        foreach(ref v;mesh.vertices.view) v.selected=true;
        return;
    }
    bool faces;
    foreach(arg;args) if(arg=="--faces") faces=true;
    auto list=ids(faces?"--faces":"--vertices");
    if(faces){
        foreach(id;list.view){
            auto f=&mesh.faces[lookup(mesh.faces,id,"UNKNOWN_FACE")];
            f.selected=true;
            if(!deleting) foreach(v;f.vertices.view) mesh.vertex(v).selected=true;
        }
        if(deleting){
            mesh.invalidate();
            size_t n;
            foreach(f;mesh.faces.view) if(!f.selected) mesh.faces[n++]=f;
            mesh.faces.len=n;
        }
    }else{
        foreach(id;list.view) mesh.vertex(id).selected=true;
        if(deleting){
            size_t n;
            foreach(v;mesh.vertices.view){
                if(!v.selected) mesh.vertices[n++]=v;
                else if(v.used) fail("VERTEX_IN_USE",3,v.id);
            }
            mesh.vertices.len=n;
        }
    }
}

void transform(string cmd)
{
    selectElements(false);
    Vec3 pivot,delta,axis;
    double angle=0;
    if(cmd=="move") delta=triple("--by");
    else{
        pivot=triple("--pivot","0,0,0");
        if(cmd=="scale") delta=triple("--factor");
        else{
            auto name=option("--axis");
            if(name=="x") axis.x=1;
            else if(name=="y") axis.y=1;
            else if(name=="z") axis.z=1;
            else fail("INVALID_AXIS",2);
            angle=scalar("--degrees")*(3.141592653589793/180);
        }
    }
    foreach(ref v;mesh.vertices.view){
        if(!v.selected) continue;
        auto p=vSub(v.position,pivot);
        if(cmd=="move") p=vAdd(p,delta);
        else if(cmd=="scale") p=v3(p.x*delta.x,p.y*delta.y,p.z*delta.z);
        else p=vAdd(vAdd(vScale(p,cos(angle)),vScale(vCross(axis,p),sin(angle))),
                    vScale(axis,vDot(axis,p)*(1-cos(angle))));
        v.position=vAdd(pivot,p);
    }
}

void addSolid()
{
    auto shape=positional();
    auto center=triple("--at","0,0,0");
    if(shape=="box"){
        auto size=triple("--size");
        if(!(size.x>0 && size.y>0 && size.z>0)) fail("INVALID_SIZE",2);
        primitive(center,size,4,true);
    }else if(shape=="cylinder"){
        double diameter=2*scalar("--radius"),height=scalar("--height");
        auto n=natural("--segments","24");
        if(diameter<=0 || height<=0 || n<3 || n>4096) fail("INVALID_CYLINDER",2);
        primitive(center,v3(diameter,height,diameter),n,false);
    }else fail("UNKNOWN_SHAPE",2);
}

JVal idRange(uint start,uint end)
{
    JArrB list;
    foreach(id;start..end) list.add(jNumInt(id));
    return list.build();
}

void report(string cmd,uint vertexStart,uint faceStart)
{
    result.add("vertexCount",jNumInt(mesh.vertices.len));
    result.add("faceCount",jNumInt(mesh.faces.len));
    result.add("uvStatus",jStrLit(mesh.size?"ready":"missing"));
    result.add("textureStatus",jStrLit(mesh.texture.length?"bound":"missing"));
    result.add("layoutRevision",jNumInt(mesh.revision));
    if(cmd=="inspect"){
        JObjectB bounds;
        bounds.add("min",vector(mesh.low));
        bounds.add("max",vector(mesh.high));
        result.add("bounds",bounds.build());
        if(flag("--vertices")) result.add("vertices",vertexList());
        if(flag("--faces")) result.add("faces",faceList(true));
    }
    if(vertexStart!=mesh.nextVertex || faceStart!=mesh.nextFace){
        JObjectB created;
        created.add("vertices",idRange(vertexStart,mesh.nextVertex));
        created.add("faces",idRange(faceStart,mesh.nextFace));
        result.add("created",created.build());
    }
    JArrB warnings;
    if(mesh.boundaries) warnings.add(jStrLit("OPEN_BOUNDARY"));
    if(mesh.unused) warnings.add(jStrLit("UNUSED_VERTICES"));
    result.add("warnings",warnings.build());
}

enum usage=q"HELP
MeshTool | static mesh editor
new FILE.mesh [--force]
add FILE.mesh box --size X,Y,Z [--at X,Y,Z]
add FILE.mesh cylinder --radius R --height H [--segments N] [--at X,Y,Z]
vertex add FILE.mesh --at X,Y,Z
face add FILE.mesh --vertices IDS
inspect FILE.mesh [--vertices] [--faces]
move FILE.mesh SELECTION --by X,Y,Z
rotate FILE.mesh SELECTION --axis x|y|z --degrees D [--pivot X,Y,Z]
scale FILE.mesh SELECTION --factor X,Y,Z [--pivot X,Y,Z]
extrude FILE.mesh --face ID --distance D
delete FILE.mesh --faces IDS | --vertices IDS
validate FILE.mesh [--textured]
uv unwrap FILE.mesh [--size 2048] [--padding 16]
uv template FILE.mesh --out guide.png
texture set FILE.mesh --image color.png --layout guide.json
uv preview FILE.mesh --out review.png
export FILE.mesh --out FILE.obj|FILE.glb|FILE.stl [--textured]
preview FILE.mesh [--texture color.png]
session FILE.mesh [--json]
SELECTION is --all, --vertices IDS or --faces IDS. Separate IDs with commas.
Use --json for automation and --force to replace generated files.
HELP";

extern(C) int main()
{
    int argc;
    auto argv=CommandLineToArgvW(cast(const(ushort)*)GetCommandLineW(),&argc);
    if(!argv) fail("INVALID_ARGUMENTS",2);
    Arr!string arguments;
    foreach(i;1..argc){
        size_t length;
        while(argv[i][length]) length++;
        arguments.add(utf16ToUtf8(argv[i],length));
    }
    LocalFree(argv);
    args=arguments.view;
    machine=flag("--json");
    force=flag("--force");
    result.add("ok",jBool(true));
    if(argc==1 || flag("--help") || flag("help")){
        if(machine){
            result.add("help",jStrLit(usage));
            emit(result.build());
        }else puts(usage.ptr);
        return 0;
    }
    auto cmd=positional();
    if(cmd=="uv" || cmd=="texture" || cmd=="vertex" || cmd=="face") cmd=join(cmd," ",positional());
    project=absPath(positional());
    if(toLower(extOf(project))!=".mesh") fail("EXPECTED_MESH",2);
    if(!lockProject(project)) fail("LOCK_FAILED",4);
    locked=true;
    if(cmd=="new"){
        checkOutput(project);
        mesh.projectId=newProjectId();
    }else{
        loadProject();
        validate();
    }
    if(cmd=="session") return runSession();
    if(cmd=="preview") return runPreview();
    bool edit=dispatch(cmd);
    if(edit) saveProject();
    unlockProject(project);
    locked=false;
    emit(result.build());
    return 0;
}

bool dispatch(string cmd)
{
    auto vertexStart=mesh.nextVertex,faceStart=mesh.nextFace;
    bool edit=true;
    switch(cmd){
        case "new": break;
        case "add": addSolid(); break;
        case "vertex add": mesh.addVertex(triple("--at")); break;
        case "face add": mesh.addFace().vertices=ids("--vertices"); break;
        case "move","rotate","scale": transform(cmd); break;
        case "delete": selectElements(true); break;
        case "extrude": extrude(natural("--face"),scalar("--distance")); break;
        case "uv unwrap": unwrap(natural("--size","2048"),natural("--padding","16")); break;
        case "texture set": bindImage(option("--image"),option("--layout")); break;
        case "inspect": edit=false; break;
        case "validate":
            edit=false;
            if(flag("--textured")) loadImage(texturePath());
            break;
        case "uv preview","uv template","export":
            edit=false;
            auto path=option("--out");
            bool textured=cmd=="export" && flag("--textured");
            finishArgs();
            if(cmd=="export") exportMesh(path,textured);
            else renderGuide(path,cmd=="uv preview");
            break;
        default: fail("UNKNOWN_COMMAND",2);
    }
    if(edit) validate();
    report(cmd,vertexStart,faceStart);
    finishArgs();
    return edit;
}

int runPreview()
{
    auto texture=option("--texture","");
    finishArgs();
    if(!mesh.faces.len) fail("EMPTY_MESH");
    if(texture.length) loadImage(texture);
    else if(mesh.texture.length && fileExists(texturePath())) loadImage(texturePath());
    unlockProject(project);
    locked=false;
    return servePreview(texture.length!=0);
}

__gshared Mesh undoState, pendingState;
__gshared bool haveUndo;
__gshared Arr!string sessionTokens;
__gshared int sessionOperation;

Face cloneFace(ref Face source)
{
    Face copy=source;
    copy.vertices=Arr!uint.init;
    copy.uv=Arr!Vec2.init;
    copy.plane=Arr!Vec2.init;
    copy.vertices.add(source.vertices.data,source.vertices.len);
    copy.uv.add(source.uv.data,source.uv.len);
    copy.plane.add(source.plane.data,source.plane.len);
    return copy;
}

Mesh cloneMesh(ref Mesh source)
{
    Mesh copy=source;
    copy.vertices=Arr!Vertex.init;
    copy.faces=Arr!Face.init;
    copy.vertices.add(source.vertices.data,source.vertices.len);
    foreach(ref f;source.faces.view) copy.faces.add(cloneFace(f));
    return copy;
}

void releaseMesh(ref Mesh state)
{
    foreach(ref f;state.faces.view){
        f.vertices.dispose();
        f.uv.dispose();
        f.plane.dispose();
    }
    state.faces.dispose();
    state.vertices.dispose();
}

void clearSelection()
{
    foreach(ref v;mesh.vertices.view) v.selected=false;
    foreach(ref f;mesh.faces.view) f.selected=false;
}

extern(Windows) int onInterrupt(uint kind)
{
    if(locked) unlockProject(project);
    ExitProcess(130);
    return 1;
}

bool readLine(ref Arr!char line)
{
    line.clear();
    int c;
    bool any;
    while((c=getc(stdin))!=EOF){
        any=true;
        if(c=='\n') break;
        line.add(cast(char)c);
    }
    if(line.len && line[line.len-1]=='\r') line.len--;
    return any;
}

bool tokenize(const(char)[] line,ref Arr!string tokens)
{
    tokens.clear();
    auto buffer=cast(char*)xmalloc(line.length+2);
    size_t i,w;
    while(true){
        while(i<line.length && (line[i]==' ' || line[i]=='\t')) i++;
        if(i>=line.length) break;
        size_t start=w;
        bool quoted;
        while(i<line.length && (quoted || (line[i]!=' ' && line[i]!='\t'))){
            if(line[i]=='"') quoted=!quoted;
            else buffer[w++]=line[i];
            i++;
        }
        if(quoted) return false;
        buffer[w]=0;
        tokens.add(cast(string)buffer[start..w]);
        w++;
    }
    return true;
}

void reply(string status)
{
    if(machine) printf("{\"ok\":true,\"session\":\"%.*s\"}\n",cast(int)status.length,status.ptr);
    else printf("%.*s\n",cast(int)status.length,status.ptr);
    fflush(stdout);
}

bool attempt()
{
    sessionActive=true;
    if(_setjmp(sessionJump.ptr,null)==0){
        if(sessionOperation==1) saveProject();
        else{
            args=sessionTokens.view;
            flag("--json");
            force=flag("--force");
            result=JObjectB.init;
            result.add("ok",jBool(true));
            auto cmd=positional();
            if(cmd=="uv" || cmd=="texture" || cmd=="vertex" || cmd=="face") cmd=join(cmd," ",positional());
            pendingEdit=dispatch(cmd);
            emit(result.build());
        }
        sessionActive=false;
        return true;
    }
    sessionActive=false;
    return false;
}

__gshared bool pendingEdit;

int runSession()
{
    finishArgs();
    SetConsoleCtrlHandler(&onInterrupt,1);
    reply("ready");
    Arr!char line;
    bool dirty,saveOnExit=true;
    while(true){
        if(!readLine(line)) break;
        if(!tokenize(line.view,sessionTokens)){
            printError("UNTERMINATED_QUOTE",0);
            continue;
        }
        if(!sessionTokens.len) continue;
        auto word=sessionTokens[0];
        if(word=="exit" || word=="quit") break;
        if(word=="discard"){
            saveOnExit=false;
            break;
        }
        if(word=="new" || word=="preview" || word=="session"){
            printError("SESSION_UNSUPPORTED",0);
            continue;
        }
        if(word=="save"){
            sessionOperation=1;
            if(attempt()){
                dirty=false;
                reply("saved");
            }
            continue;
        }
        if(word=="undo"){
            if(!haveUndo){
                printError("NOTHING_TO_UNDO",0);
                continue;
            }
            releaseMesh(mesh);
            mesh=undoState;
            haveUndo=false;
            dirty=true;
            reply("undone");
            continue;
        }
        sessionOperation=0;
        pendingState=cloneMesh(mesh);
        if(attempt()){
            clearSelection();
            if(pendingEdit){
                if(haveUndo) releaseMesh(undoState);
                undoState=pendingState;
                haveUndo=true;
                dirty=true;
            }else releaseMesh(pendingState);
        }else{
            releaseMesh(mesh);
            mesh=pendingState;
        }
    }
    if(saveOnExit && dirty){
        sessionOperation=1;
        if(!attempt()) saveOnExit=false;
    }
    unlockProject(project);
    locked=false;
    reply(saveOnExit?"closed":"discarded");
    return 0;
}
