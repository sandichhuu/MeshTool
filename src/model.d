module model;
public import util, json, geom;
public import core.stdc.math, core.stdc.stdio, core.stdc.stdlib, core.stdc.string;

struct Vertex
{
    uint id;
    Vec3 position;
    bool selected, used;
}

struct Face
{
    uint id;
    Arr!uint vertices;
    Arr!Vec2 uv, plane;
    Vec3 normal, center;
    bool selected;
}

struct Mesh
{
    string projectId, texture;
    uint nextVertex = 1, nextFace = 1, revision, size, padding;
    Arr!Vertex vertices;
    Arr!Face faces;
    Vec3 low, high;
    size_t boundaries, unused;

    uint addVertex(Vec3 p)
    {
        if(nextVertex == uint.max) fail("ID_LIMIT");
        vertices.add(Vertex(nextVertex++,p));
        return nextVertex-1;
    }

    void invalidate()
    {
        if(!size) return;
        size = padding = 0;
        texture = null;
        foreach(ref f; faces.view) f.uv.clear();
    }

    ref Face addFace()
    {
        if(nextFace == uint.max) fail("ID_LIMIT");
        invalidate();
        Face f;
        f.id = nextFace++;
        faces.add(f);
        return faces[faces.len-1];
    }

    ref Vertex vertex(uint id)
    {
        return vertices[lookup(vertices,id,"UNKNOWN_VERTEX")];
    }
}

T[] view(T)(ref Arr!T list)
{
    return list.data[0..list.len];
}

size_t lookup(T)(ref Arr!T list,uint id,string error)
{
    size_t a,b=list.len;
    while(a<b){
        auto mid=(a+b)/2;
        if(list[mid].id<id) a=mid+1;
        else b=mid;
    }
    if(a==list.len || list[a].id!=id) fail(error,3,id);
    return a;
}

__gshared Mesh mesh;
__gshared string project;
__gshared bool locked, force, machine, sessionActive;
__gshared ubyte[512] sessionJump;
__gshared JObjectB result;

string encode(JVal value)
{
    Str s;
    if(!jsonWrite(&value,&s)) fail("INVALID_JSON");
    return s.str();
}

void emit(JVal value)
{
    auto s=encode(value);
    fwrite(s.ptr,1,s.length,stdout);
    puts("");
    fflush(stdout);
}

void printError(string code,uint id)
{
    if(machine){
        printf("{\"ok\":false,\"error\":{\"code\":\"%.*s\",",cast(int)code.length,code.ptr);
        if(id) printf("\"ids\":[%u]",id);
        else printf("\"ids\":[]");
        puts("}}");
        fflush(stdout);
    }else{
        fprintf(stderr,"%.*s",cast(int)code.length,code.ptr);
        if(id) fprintf(stderr," (%u)",id);
        fprintf(stderr,"\n");
        fflush(stderr);
    }
}

void fail(string code,int status=3,uint id=0)
{
    printError(code,id);
    if(sessionActive) longjmp(sessionJump.ptr,1);
    if(locked) unlockProject(project);
    exit(status);
}

string join(string a,string b,string c="")
{
    Str s;
    s.add(a);
    s.add(b);
    s.add(c);
    return s.str();
}

void checkOutput(string path)
{
    if(!force && fileExists(path)) fail("OUTPUT_EXISTS",4);
}

void saveBytes(string path,const(ubyte)* bytes,size_t length)
{
    auto temp=join(path,".",newProjectId());
    if(!writeFile(temp,bytes,length) || !atomicReplace(temp,path)){
        deleteFile(temp);
        fail("WRITE_FAILED",4);
    }
}

void saveText(string path,string s)
{
    saveBytes(path,cast(const(ubyte)*)s.ptr,s.length);
}

JVal readJson(string path)
{
    Bytes data;
    JVal value;
    if(!readFile(path,&data)) fail("READ_FAILED",4);
    if(!jsonParseStrict(cast(char*)data.data,data.len,&value)) fail("INVALID_JSON");
    return value;
}

JVal field(JVal obj,string key)
{
    foreach(i,k;obj.keys) if(k==key) return obj.ovals[i];
    fail("MISSING_FIELD");
    return JVal.init;
}

uint integer(JVal v)
{
    if(!v.isInteger || v.integer<0 || v.integer>uint.max) fail("INVALID_INTEGER");
    return cast(uint)v.integer;
}

string asString(JVal v)
{
    if(v.kind!=JKind.jstr) fail("INVALID_STRING");
    foreach(c;v.str) if(!c) fail("INVALID_STRING");
    return v.str;
}

JVal[] array(JVal v)
{
    if(v.kind!=JKind.jarr) fail("INVALID_ARRAY");
    return v.items[0..v.n];
}

double number(JVal v)
{
    if(v.kind!=JKind.jnum || !isfinite(v.num)) fail("INVALID_NUMBER");
    return v.num;
}

JVal vector(Vec3 p)
{
    JArrB a;
    a.add(jNum(p.x));
    a.add(jNum(p.y));
    a.add(jNum(p.z));
    return a.build();
}

void metadata(ref JObjectB obj)
{
    obj.add("projectId",jStrLit(mesh.projectId));
    obj.add("layoutRevision",jNumInt(mesh.revision));
    obj.add("size",jNumInt(mesh.size));
    obj.add("padding",jNumInt(mesh.padding));
}

JVal vertexList()
{
    JArrB list;
    foreach(v;mesh.vertices.view){
        JObjectB obj;
        obj.add("id",jNumInt(v.id));
        obj.add("position",vector(v.position));
        list.add(obj.build());
    }
    return list.build();
}

JVal faceList(bool details=false,bool guide=false)
{
    JArrB list;
    foreach(ref f;mesh.faces.view){
        JObjectB obj;
        obj.add("id",jNumInt(f.id));
        if(!guide){
            JArrB ids;
            foreach(id;f.vertices.view) ids.add(jNumInt(id));
            obj.add("vertices",ids.build());
        }
        if(details || guide) obj.add("normal",vector(f.normal));
        if(details) obj.add("center",vector(f.center));
        JArrB coords;
        double scale=guide?mesh.size:1;
        foreach(p;f.uv.view){
            JArrB pair;
            pair.add(jNum(p.x*scale));
            pair.add(jNum(p.y*scale));
            coords.add(pair.build());
        }
        obj.add(guide?"pixels":"uv",coords.build());
        list.add(obj.build());
    }
    return list.build();
}

void saveProject()
{
    JObjectB obj;
    metadata(obj);
    obj.add("version",jNumInt(1));
    obj.add("nextVertex",jNumInt(mesh.nextVertex));
    obj.add("nextFace",jNumInt(mesh.nextFace));
    obj.add("texture",jStrLit(mesh.texture));
    obj.add("vertices",vertexList());
    obj.add("faces",faceList());
    saveText(project,encode(obj.build()));
}

void loadProject()
{
    auto root=readJson(project);
    if(integer(root.field("version"))!=1) fail("INVALID_VERSION");
    mesh.projectId=asString(root.field("projectId"));
    mesh.texture=asString(root.field("texture"));
    mesh.size=integer(root.field("size"));
    mesh.padding=integer(root.field("padding"));
    mesh.revision=integer(root.field("layoutRevision"));
    mesh.nextVertex=integer(root.field("nextVertex"));
    mesh.nextFace=integer(root.field("nextFace"));
    if(!mesh.projectId.length || !mesh.nextVertex || !mesh.nextFace ||
       mesh.size>8192 || (mesh.size && (!mesh.revision || mesh.padding>mesh.size/2)) ||
       (!mesh.size && mesh.texture.length)) fail("INVALID_PROJECT");
    uint last;
    foreach(item;array(root.field("vertices"))){
        uint id=integer(item.field("id"));
        if(id<=last || id>=mesh.nextVertex) fail("INVALID_VERTEX",3,id);
        last=id;
        auto p=array(item.field("position"));
        if(p.length!=3) fail("INVALID_POSITION");
        mesh.vertices.add(Vertex(id,v3(number(p[0]),number(p[1]),number(p[2]))));
    }
    last=0;
    foreach(item;array(root.field("faces"))){
        Face f;
        f.id=integer(item.field("id"));
        if(f.id<=last || f.id>=mesh.nextFace) fail("INVALID_FACE",3,f.id);
        last=f.id;
        foreach(id;array(item.field("vertices"))) f.vertices.add(integer(id));
        foreach(pair;array(item.field("uv"))){
            auto p=array(pair);
            if(p.length!=2) fail("INVALID_UV");
            f.uv.add(Vec2(number(p[0]),number(p[1])));
        }
        mesh.faces.add(f);
    }
}
struct Edge
{
    ulong key;
    uint face;
    bool forward;
}

extern(C) int compareEdges(const(void)* a,const(void)* b)
{
    auto x=(cast(const(Edge)*)a).key;
    auto y=(cast(const(Edge)*)b).key;
    return (x>y)-(x<y);
}

void simplePolygon(Vec2[] p,uint id,double tolerance)
{
    if(fabs(signedArea2(p.ptr,p.length))<=tolerance*tolerance) fail("ZERO_AREA",3,id);
    foreach(i,a;p){
        auto b=p[(i+1)%p.length];
        if(dot2(sub2(a,b),sub2(a,b))<=tolerance*tolerance) fail("REPEATED_CORNER",3,id);
        foreach(j,c;p){
            auto k=(j+1)%p.length;
            if(i!=j && i!=k && distPointSeg2(a,c,p[k])<=tolerance) fail("SELF_INTERSECTION",3,id);
            if(i<j && j!=i+1 && k!=i && segsProperIntersect2(a,b,c,p[k])) fail("SELF_INTERSECTION",3,id);
        }
    }
}

void validate()
{
    mesh.unused=mesh.boundaries=0;
    foreach(i,ref v;mesh.vertices.view){
        v.used=false;
        auto p=v.position;
        if(!isfinite(p.x)||!isfinite(p.y)||!isfinite(p.z)||vLen(p)>float.max) fail("INVALID_POSITION",3,v.id);
        if(!i) mesh.low=mesh.high=p;
        mesh.low=v3(fmin(mesh.low.x,p.x),fmin(mesh.low.y,p.y),fmin(mesh.low.z,p.z));
        mesh.high=v3(fmax(mesh.high.x,p.x),fmax(mesh.high.y,p.y),fmax(mesh.high.z,p.z));
    }
    Arr!Edge edges;
    Arr!Vec3 points;
    foreach(ref f;mesh.faces.view){
        auto ids=f.vertices.view;
        if(ids.length<3) fail("TOO_FEW_CORNERS",3,f.id);
        points.clear();
        foreach(i,id;ids){
            mesh.vertex(id).used=true;
            points.add(mesh.vertex(id).position);
            uint b=ids[(i+1)%ids.length];
            ulong key=id<b?(cast(ulong)id<<32)|b:(cast(ulong)b<<32)|id;
            edges.add(Edge(key,f.id,id<b));
        }
        f.normal=vNorm(newell(points.data,points.len));
        if(!vLen(f.normal)) fail("ZERO_AREA",3,f.id);
        f.center=centroid(points.data,points.len);
        auto u=basisU(f.normal);
        auto v=vCross(f.normal,u);
        f.plane.clear();
        double extent=0;
        foreach(p;points.view) extent=fmax(extent,vLen(vSub(p,f.center)));
        foreach(p;points.view){
            auto delta=vSub(p,f.center);
            if(fabs(vDot(delta,f.normal))>extent*1e-8) fail("NON_PLANAR",3,f.id);
            f.plane.add(Vec2(vDot(delta,u),vDot(delta,v)));
        }
        simplePolygon(f.plane.view,f.id,extent*1e-10);
        if(f.uv.len!=(mesh.size?ids.length:0)) fail("INVALID_UV",3,f.id);
    }
    if(edges.len) qsort(edges.data,edges.len,Edge.sizeof,&compareEdges);
    for(size_t i=0;i<edges.len;){
        size_t j=i+1;
        while(j<edges.len && edges[j].key==edges[i].key) j++;
        if(j-i>2) fail("NON_MANIFOLD",3,edges[i].face);
        if(j-i==1) mesh.boundaries++;
        else if(edges[i].forward==edges[i+1].forward) fail("WINDING",3,edges[i].face);
        i=j;
    }
    foreach(v;mesh.vertices.view) if(!v.used) mesh.unused++;
    edges.dispose();
    points.dispose();
}

void connect(uint[] bottom,uint[] top)
{
    auto n=top.length;
    auto cap=&mesh.addFace();
    cap.vertices.add(top.ptr,n);
    auto base=&mesh.addFace();
    foreach_reverse(id;bottom) base.vertices.add(id);
    foreach(i,id;bottom){
        auto j=(i+1)%n;
        auto side=&mesh.addFace();
        side.vertices.add(id);
        side.vertices.add(bottom[j]);
        side.vertices.add(top[j]);
        side.vertices.add(top[i]);
    }
}

void primitive(Vec3 center,Vec3 size,uint segments,bool box)
{
    Arr!uint bottom,top;
    foreach(i;0..segments){
        double angle=2*3.141592653589793*i/segments;
        double x=box?(i<2?-1:1):cos(angle);
        double z=box?(i==0||i==3?-1:1):-sin(angle);
        bottom.add(mesh.addVertex(vAdd(center,v3(x*size.x/2,-size.y/2,z*size.z/2))));
        top.add(mesh.addVertex(vAdd(center,v3(x*size.x/2,size.y/2,z*size.z/2))));
    }
    connect(bottom.view,top.view);
}

void extrude(uint id,double distance)
{
    auto index=lookup(mesh.faces,id,"UNKNOWN_FACE");
    auto face=mesh.faces[index];
    Arr!uint cap;
    foreach(v;face.vertices.view)
        cap.add(mesh.addVertex(vAdd(mesh.vertex(v).position,vScale(face.normal,distance))));
    mesh.invalidate();
    mesh.faces[index].vertices=cap;
    foreach(i,v;face.vertices.view){
        auto j=(i+1)%cap.len;
        auto side=&mesh.addFace();
        side.vertices.add(v);
        side.vertices.add(face.vertices[j]);
        side.vertices.add(cap[j]);
        side.vertices.add(cap[i]);
    }
}

struct Triangle
{
    size_t face;
    uint[3] corners;
}

double turn(Vec2 a,Vec2 b,Vec2 c)
{
    return cross2(sub2(b,a),sub2(c,a));
}

Arr!Triangle triangulate()
{
    Arr!Triangle triangles;
    Arr!uint ring;
    foreach(index,ref f;mesh.faces.view){
        ring.clear();
        auto p=f.plane.view;
        foreach(i;0..p.length) ring.add(cast(uint)i);
        while(ring.len>=3){
            bool clipped;
            foreach(i,b;ring.view){
                auto a=ring[(i+ring.len-1)%ring.len];
                auto c=ring[(i+1)%ring.len];
                if(turn(p[a],p[b],p[c])<=0) continue;
                bool blocked;
                foreach(d;ring.view){
                    if(d==a || d==b || d==c) continue;
                    if(turn(p[a],p[b],p[d])>=0 && turn(p[b],p[c],p[d])>=0 && turn(p[c],p[a],p[d])>=0){
                        blocked=true;
                        break;
                    }
                }
                if(blocked) continue;
                Triangle t;
                t.face=index;
                t.corners=[a,b,c];
                triangles.add(t);
                memmove(ring.data+i,ring.data+i+1,(ring.len-i-1)*uint.sizeof);
                ring.len--;
                clipped=true;
                break;
            }
            if(!clipped) fail("TRIANGULATION_FAILED",3,f.id);
        }
    }
    return triangles;
}
