import std.concurrency : Tid, send, spawn, thisTid, receiveTimeout;
import core.time : seconds;

void worker(Tid dest, int value)
{
    send(dest, value * 2);
}

unittest
{
    int result;
    spawn(&worker, thisTid, 21);
    bool received = receiveTimeout(2.seconds, (int v) { result = v; });
    assert(received && result == 42);
}
