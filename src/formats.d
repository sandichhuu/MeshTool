module formats;
import model, atlas;

void putFloat(ref Bytes data,double value)
{
    float f=cast(float)value;
    data.add(cast(ubyte*)&f,4);
}

void putVector(ref Bytes data,Vec3 p)
{
    data.putFloat(p.x);
    data.putFloat(p.y);
    data.putFloat(p.z);
}

void writeStl(string path,Triangle[] triangles)
{
    Bytes data;
    foreach(i;0..80) data.add(0);
    data.addU32LE(cast(uint)triangles.length);
    foreach(t;triangles){
        auto f=&mesh.faces[t.face];
        data.putVector(f.normal);
        foreach(i;t.corners) data.putVector(mesh.vertex(f.vertices[i]).position);
        data.addU16LE(0);
    }
    saveBytes(path,data.data,data.len);
}

void line(ref Str s,string prefix,Vec3 v)
{
    s.add(prefix);
    s.addReal(v.x);
    s.add(" ");
    s.addReal(v.y);
    s.add(" ");
    s.addReal(v.z);
    s.add("\n");
}

void writeObj(string path,Triangle[] triangles)
{
    Str s;
    auto material=changeExt(path,".mtl");
    auto color=changeExt(path,".png");
    if(imageBytes.len){
        checkOutput(material);
        if(strCaseCmp(absPath(color),absPath(texturePath()))!=0){
            checkOutput(color);
            saveBytes(color,imageBytes.data,imageBytes.len);
        }
        saveText(material,join("newmtl color\nKd 1 1 1\nmap_Kd ",baseName(color),"\n"));
        s.add(join("mtllib ",baseName(material),"\nusemtl color\n"));
    }
    foreach(v;mesh.vertices.view) s.line("v ",v.position);
    Arr!size_t offsets;
    size_t offset=1;
    foreach(ref f;mesh.faces.view){
        s.line("vn ",f.normal);
        offsets.add(offset);
        foreach(p;f.uv.view){
            s.add("vt ");
            s.addReal(p.x);
            s.add(" ");
            s.addReal(1-p.y);
            s.add("\n");
            offset++;
        }
    }
    foreach(t;triangles){
        s.add("f");
        foreach(i;t.corners){
            s.add(" ");
            s.addInt(lookup(mesh.vertices,mesh.faces[t.face].vertices[i],"UNKNOWN_VERTEX")+1);
            s.add("/");
            if(mesh.size) s.addInt(offsets[t.face]+i);
            s.add("/");
            s.addInt(t.face+1);
        }
        s.add("\n");
    }
    saveText(path,s.str());
}

struct Geometry
{
    Bytes data;
    uint vertices,indices,indexOffset;
    Vec3 low,high;
}

Geometry geometry(Triangle[] triangles)
{
    Geometry g;
    Arr!uint offsets;
    foreach(ref f;mesh.faces.view){
        offsets.add(g.vertices);
        foreach(i,id;f.vertices.view){
            auto p=mesh.vertex(id).position;
            p=v3(cast(float)p.x,cast(float)p.y,cast(float)p.z);
            if(!g.vertices) g.low=g.high=p;
            g.low=v3(fmin(g.low.x,p.x),fmin(g.low.y,p.y),fmin(g.low.z,p.z));
            g.high=v3(fmax(g.high.x,p.x),fmax(g.high.y,p.y),fmax(g.high.z,p.z));
            g.data.putVector(p);
            g.data.putVector(f.normal);
            if(mesh.size){
                g.data.putFloat(f.uv[i].x);
                g.data.putFloat(f.uv[i].y);
            }
            g.vertices++;
        }
    }
    g.indexOffset=cast(uint)g.data.len;
    foreach(t;triangles) foreach(i;t.corners){
        g.data.addU32LE(offsets[t.face]+i);
        g.indices++;
    }
    return g;
}

void writeGlb(string path,Triangle[] triangles)
{
    auto g=geometry(triangles);
    auto imageOffset=g.data.len;
    if(imageBytes.len) g.data.add(imageBytes.data,imageBytes.len);
    Str s;
    s.add(`{"asset":{"version":"2.0","generator":"MeshTool"},"scene":0,"scenes":[{"nodes":[0]}],"nodes":[{"mesh":0}],"meshes":[{"primitives":[{"attributes":{"POSITION":0,"NORMAL":1`);
    if(mesh.size) s.add(`,"TEXCOORD_0":3`);
    s.add(`},"indices":2`);
    if(imageBytes.len) s.add(`,"material":0`);
    s.add(`}]}],"buffers":[{"byteLength":`);
    s.addInt(g.data.len);
    s.add(`}],"bufferViews":[{"buffer":0,"byteStride":`);
    s.addInt(mesh.size?32:24);
    s.add(`,"byteLength":`);
    s.addInt(g.indexOffset);
    s.add(`},{"buffer":0,"byteOffset":`);
    s.addInt(g.indexOffset);
    s.add(`,"byteLength":`);
    s.addInt(g.indices*4);
    if(imageBytes.len){
        s.add(`},{"buffer":0,"byteOffset":`);
        s.addInt(imageOffset);
        s.add(`,"byteLength":`);
        s.addInt(imageBytes.len);
    }
    s.add(`}],"accessors":[{"bufferView":0,"componentType":5126,"type":"VEC3","count":`);
    s.addInt(g.vertices);
    s.add(`,"min":`);
    s.add(encode(vector(g.low)));
    s.add(`,"max":`);
    s.add(encode(vector(g.high)));
    s.add(`},{"bufferView":0,"byteOffset":12,"componentType":5126,"type":"VEC3","count":`);
    s.addInt(g.vertices);
    s.add(`},{"bufferView":1,"componentType":5125,"type":"SCALAR","count":`);
    s.addInt(g.indices);
    if(mesh.size){
        s.add(`},{"bufferView":0,"byteOffset":24,"componentType":5126,"type":"VEC2","count":`);
        s.addInt(g.vertices);
    }
    s.add(`}]`);
    if(imageBytes.len)
        s.add(`,"images":[{"bufferView":2,"mimeType":"image/png"}],"textures":[{"source":0}],"materials":[{"pbrMetallicRoughness":{"baseColorTexture":{"index":0},"metallicFactor":0,"roughnessFactor":0.85}}]`);
    s.add("}");
    while(s.len%4) s.add(" ");
    while(g.data.len%4) g.data.add(0);
    Bytes glb;
    glb.addU32LE(0x46546c67);
    glb.addU32LE(2);
    glb.addU32LE(cast(uint)(28+s.len+g.data.len));
    glb.addU32LE(cast(uint)s.len);
    glb.addU32LE(0x4e4f534a);
    glb.add(cast(ubyte*)s.data,s.len);
    glb.addU32LE(cast(uint)g.data.len);
    glb.addU32LE(0x004e4942);
    glb.add(g.data.data,g.data.len);
    saveBytes(path,glb.data,glb.len);
}

void exportMesh(string path,bool textured)
{
    auto ext=toLower(extOf(path));
    if(ext!=".glb" && ext!=".obj" && ext!=".stl") fail("INVALID_FORMAT",2);
    if(ext==".stl" && textured) fail("STL_HAS_NO_TEXTURE",2);
    if(!mesh.faces.len) fail("EMPTY_MESH");
    checkOutput(path);
    if(ext!=".stl"){
        if(textured || mesh.texture.length) loadImage(texturePath());
        else if(mesh.size) validateLayout();
    }
    auto triangles=triangulate();
    result.add("triangleCount",jNumInt(triangles.len));
    if(ext==".stl") writeStl(path,triangles.view);
    else if(ext==".obj") writeObj(path,triangles.view);
    else writeGlb(path,triangles.view);
}
