module atlas;
import model, png;

__gshared Bytes imageBytes;
__gshared PngImage image;

struct Bounds
{
    double left=double.max, top=double.max, right=-double.max, bottom=-double.max;

    void include(Vec2 p)
    {
        left=fmin(left,p.x);
        right=fmax(right,p.x);
        top=fmin(top,p.y);
        bottom=fmax(bottom,p.y);
    }
}

void validateLayout()
{
    if(!mesh.size || !mesh.faces.len) fail("MISSING_LAYOUT");
    Arr!Bounds boxes;
    foreach(i,ref f;mesh.faces.view){
        Bounds b;
        foreach(p;f.uv.view){
            if(!(p.x>=0 && p.x<=1 && p.y>=0 && p.y<=1)) fail("UV_BOUNDS",3,f.id);
            b.include(p);
        }
        simplePolygon(f.uv.view,f.id,1e-12);
        foreach(j,other;boxes.view){
            if(other.right<=b.left || other.left>=b.right || other.top>=b.bottom || other.bottom<=b.top) continue;
            auto previous=mesh.faces[j].uv;
            if(polysOverlap2(previous.data,previous.len,f.uv.data,f.uv.len)) fail("UV_OVERLAP",3,f.id);
        }
        boxes.add(b);
    }
}

bool pack(Bounds[] boxes,double scale,bool apply)
{
    double x=mesh.padding,y=x,row=0;
    double limit=mesh.size-mesh.padding;
    foreach(i,b;boxes){
        double width=(b.right-b.left)*scale;
        double height=(b.bottom-b.top)*scale;
        if(x+width>limit){
            x=mesh.padding;
            y+=row+mesh.padding;
            row=0;
        }
        if(x+width>limit || y+height>limit) return false;
        if(apply){
            if(width<1 || height<1) fail("ATLAS_TOO_SMALL",3,mesh.faces[i].id);
            auto f=&mesh.faces[i];
            f.uv.clear();
            foreach(p;f.plane.view)
                f.uv.add(Vec2((x+(p.x-b.left)*scale)/mesh.size,(y+(b.bottom-p.y)*scale)/mesh.size));
        }
        row=fmax(row,height);
        x+=width+mesh.padding;
    }
    return true;
}

void unwrap(uint size,uint padding)
{
    if(size>8192 || padding>=size/2 || !mesh.faces.len || mesh.revision==uint.max) fail("INVALID_ATLAS");
    mesh.size=size;
    mesh.padding=padding;
    Arr!Bounds boxes;
    double largest=0;
    foreach(ref f;mesh.faces.view){
        Bounds b;
        foreach(p;f.plane.view) b.include(p);
        boxes.add(b);
        largest=fmax(largest,fmax(b.right-b.left,b.bottom-b.top));
    }
    double low=0,high=size/largest;
    foreach(i;0..48){
        auto mid=(low+high)/2;
        if(pack(boxes.view,mid,false)) low=mid;
        else high=mid;
    }
    if(!pack(boxes.view,low,true)) fail("ATLAS_TOO_SMALL");
    validateLayout();
    mesh.texture=null;
    mesh.revision++;
}

string texturePath()
{
    auto path=mesh.texture;
    if(!path.length) fail("MISSING_TEXTURE");
    if(path[0]=='/' || path[0]=='\\' || (path.length>1 && path[1]==':')) return path;
    return join(dirName(project),"/",path);
}

void loadImage(string path)
{
    validateLayout();
    if(!readFile(path,&imageBytes)) fail("IMAGE_READ_FAILED",4);
    string error;
    uint w,h;
    if(!pngInfo(imageBytes.data,imageBytes.len,&w,&h) || w!=mesh.size || h!=mesh.size) fail("IMAGE_SIZE");
    if(!pngDecode(imageBytes.data,imageBytes.len,&image,&error)) fail("INVALID_PNG");
}

void bindImage(string path,string layout)
{
    auto guide=readJson(layout);
    if(asString(guide.field("projectId"))!=mesh.projectId ||
       integer(guide.field("layoutRevision"))!=mesh.revision ||
       integer(guide.field("width"))!=mesh.size || integer(guide.field("height"))!=mesh.size)
        fail("STALE_LAYOUT");
    loadImage(path);
    bool absolute;
    if(!bindTexturePath(dirName(project),path,&mesh.texture,&absolute)) fail("INVALID_PATH",4);
    result.add("absolute",jBool(absolute));
}

void drawLine(Vec2 a,Vec2 b,ubyte* pixels)
{
    double dx=b.x-a.x,dy=b.y-a.y;
    uint steps=cast(uint)ceil(fmax(fabs(dx),fabs(dy))*mesh.size)+1;
    foreach(i;0..steps+1){
        double t=cast(double)i/steps;
        auto x=cast(uint)fmin(mesh.size-1,(a.x+dx*t)*mesh.size);
        auto y=cast(uint)fmin(mesh.size-1,(a.y+dy*t)*mesh.size);
        auto pixel=pixels+4*(y*mesh.size+x);
        pixel[0]=0;
        pixel[1]=190;
        pixel[2]=255;
        pixel[3]=255;
    }
}

void renderGuide(string path,bool overlay)
{
    if(toLower(extOf(path))!=".png") fail("EXPECTED_PNG",2);
    checkOutput(path);
    auto layout=changeExt(path,".json");
    if(overlay){
        if(strCaseCmp(absPath(path),absPath(texturePath()))==0) fail("SOURCE_OVERWRITE",4);
        loadImage(texturePath());
    }else{
        validateLayout();
        checkOutput(layout);
        image.rgba=cast(ubyte*)calloc(mesh.size*mesh.size,4);
        if(!image.rgba) oom();
    }
    foreach(ref f;mesh.faces.view)
        foreach(i,p;f.uv.view) drawLine(p,f.uv[(i+1)%f.uv.len],image.rgba);
    auto pngData=pngEncode(mesh.size,mesh.size,image.rgba);
    if(!pngData.len) fail("PNG_FAILED");
    if(!overlay){
        JObjectB guide;
        metadata(guide);
        guide.add("width",jNumInt(mesh.size));
        guide.add("height",jNumInt(mesh.size));
        guide.add("faces",faceList(false,true));
        saveText(layout,encode(guide.build()));
    }
    saveBytes(path,pngData.data,pngData.len);
}
