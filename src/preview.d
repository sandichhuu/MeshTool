module preview;
import model, formats, atlas;
import core.sys.windows.winsock2;
import core.sys.windows.windows : GetTickCount;

pragma(lib,"ws2_32");
pragma(lib,"shell32");
extern(Windows) void* ShellExecuteA(void*,const(char)*,const(char)*,const(char)*,const(char)*,int);

bool sendAll(SOCKET client,const(void)* bytes,size_t count)
{
    while(count){
        int sent=send(client,bytes,cast(int)count,0);
        if(sent<=0) return false;
        bytes+=sent;
        count-=sent;
    }
    return true;
}

bool reply(SOCKET client,string mime,const(void)* data,size_t length)
{
    Str header;
    header.add("HTTP/1.1 200 OK\r\nConnection: close\r\nCache-Control: no-store\r\nContent-Type: ");
    header.add(mime);
    header.add("\r\nContent-Length: ");
    header.addInt(length);
    header.add("\r\n\r\n");
    bool ok=sendAll(client,header.data,header.len) && sendAll(client,data,length);
    free(header.data);
    return ok;
}

bool request(SOCKET client,string route,string page,ref Geometry g)
{
    int timeout=1500;
    setsockopt(client,SOL_SOCKET,SO_RCVTIMEO,&timeout,4);
    setsockopt(client,SOL_SOCKET,SO_SNDTIMEO,&timeout,4);
    char[8192] buffer;
    size_t n;
    while(n<buffer.length){
        int count=recv(client,buffer.ptr+n,cast(int)(buffer.length-n),0);
        if(count<=0) return false;
        n+=count;
        if(n>=4 && buffer[n-4..n]=="\r\n\r\n") break;
    }
    auto start=4+route.length;
    if(n<=start || buffer[0..4]!="GET " || buffer[4..start]!=route) return false;
    size_t end=start;
    while(end<n && buffer[end]!=' ') end++;
    auto path=buffer[start..end];
    if(path=="live"){
        enum stream="HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-store\r\n\r\n: connected\n\n";
        return sendAll(client,stream.ptr,stream.length);
    }
    if(!path.length) reply(client,"text/html; charset=utf-8",page.ptr,page.length);
    else if(path=="geometry") reply(client,"application/octet-stream",g.data.data,g.data.len);
    else if(path=="image" && imageBytes.len) reply(client,"image/png",imageBytes.data,imageBytes.len);
    else reply(client,"text/plain",null,0);
    return false;
}

bool ready(SOCKET client,fd_set* reads)
{
    foreach(s;reads.fd_array[0..reads.fd_count]) if(s==client) return true;
    return false;
}

int servePreview(bool startTextured)
{
    auto triangles=triangulate();
    auto g=geometry(triangles.view);
    uint first=0;
    foreach(ref face;mesh.faces.view){
        uint corners=cast(uint)face.vertices.len;
        foreach(i;0..corners){
            g.data.addU32LE(first+i);
            g.data.addU32LE(first+(i+1)%corners);
        }
        first+=corners;
    }
    auto diagonalOffset=g.data.len;
    first=0;
    size_t faceIndex=0;
    foreach(t;triangles.view){
        while(faceIndex<t.face){
            first+=cast(uint)mesh.faces[faceIndex].vertices.len;
            faceIndex++;
        }
        auto corners=mesh.faces[t.face].vertices.len;
        foreach(i,a;t.corners){
            auto b=t.corners[(i+1)%3];
            if(b<=a+1 || (a==0 && b==corners-1)) continue;
            g.data.addU32LE(first+a);
            g.data.addU32LE(first+b);
        }
    }
    Str page;
    page.add("<!doctype html><script>const model={center:");
    page.add(encode(vector(vScale(vAdd(g.low,g.high),.5))));
    page.add(",radius:");
    page.addReal(vLen(vSub(g.high,g.low))*.5);
    page.add(",offset:");
    page.addInt(g.indexOffset);
    page.add(",indices:");
    page.addInt(g.indices);
    page.add(",diagonalOffset:");
    page.addInt(diagonalOffset);
    page.add(",startTextured:");
    page.add(startTextured?"true":"false");
    page.add(",stride:");
    page.addInt(mesh.size?32:24);
    page.add(",texture:");
    page.add(imageBytes.len?"true":"false");
    page.add("}</script>");
    page.add(import("viewer.html"));
    WSADATA info;
    if(WSAStartup(0x202,&info)) fail("NETWORK_FAILED",4);
    scope(exit) WSACleanup();
    auto listener=socket(AF_INET,SOCK_STREAM,0);
    sockaddr_in address=void;
    memset(&address,0,address.sizeof);
    address.sin_family=AF_INET;
    uint loopback=inet_addr("127.0.0.1");
    memcpy(&address.sin_addr,&loopback,4);
    int length=address.sizeof;
    if(bind(listener,cast(sockaddr*)&address,length) || listen(listener,8) ||
       getsockname(listener,cast(sockaddr*)&address,&length)) fail("LISTEN_FAILED",4);
    scope(exit) closesocket(listener);
    auto route=join("/",newProjectId(),"/");
    Str url;
    url.add("http://127.0.0.1:");
    url.addInt(ntohs(address.sin_port));
    url.add(route);
    version(PreviewTest) {}
    else if(cast(size_t)ShellExecuteA(null,"open",url.data,null,null,1)<=32) fail("BROWSER_FAILED",4);
    result.add("url",jStrLit(url.str()));
    emit(result.build());
    SOCKET[32] viewers;
    size_t count;
    uint since=GetTickCount();
    bool connected;
    while(count || GetTickCount()-since<(connected?3000:30000)){
        fd_set reads;
        reads.fd_array[0]=listener;
        reads.fd_count=1;
        foreach(s;viewers[0..count]) reads.fd_array[reads.fd_count++]=s;
        timeval wait=timeval(0,200000);
        if(select(0,&reads,null,null,&wait)<0) return 4;
        foreach_reverse(i;0..count){
            if(!ready(viewers[i],&reads)) continue;
            closesocket(viewers[i]);
            viewers[i]=viewers[--count];
            if(!count) since=GetTickCount();
        }
        if(ready(listener,&reads)){
            auto client=accept(listener,null,null);
            if(client==INVALID_SOCKET) continue;
            if(count<viewers.length && request(client,route,page.str(),g)){
                viewers[count++]=client;
                connected=true;
            }else closesocket(client);
        }
    }
    return connected?0:4;
}

