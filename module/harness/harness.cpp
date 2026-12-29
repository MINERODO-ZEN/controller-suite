// Loads the module into a plain LuaJIT state created by the game's lua_shared.dll.
// consuite_harness <GarrysMod dir> <module.dll> <script.lua> [times]
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iterator>
#include <string>

struct lua_State;

static int SleepMs( lua_State* L )
{
    static auto check = reinterpret_cast<double ( * )( lua_State*, int )>(
        GetProcAddress( GetModuleHandleA( "lua_shared.dll" ), "luaL_checknumber" ) );
    Sleep( DWORD( check( L, 1 ) ) );
    return 0;
}

// readfile( path ) -> contents or nil; this Lua has no io library
static int ReadFileText( lua_State* L )
{
    static HMODULE lua = GetModuleHandleA( "lua_shared.dll" );
    static auto check = reinterpret_cast<const char* ( * )( lua_State*, int, size_t* )>( GetProcAddress( lua, "luaL_checklstring" ) );
    static auto push = reinterpret_cast<void ( * )( lua_State*, const char*, size_t )>( GetProcAddress( lua, "lua_pushlstring" ) );
    std::ifstream file( check( L, 1, nullptr ), std::ios::binary );
    if ( !file ) return 0;
    const std::string data( ( std::istreambuf_iterator<char>( file ) ), {} );
    push( L, data.data(), data.size() );
    return 1;
}

// GMod's own print needs the engine.
static int Print( lua_State* L )
{
    static HMODULE lua = GetModuleHandleA( "lua_shared.dll" );
    static auto top = reinterpret_cast<int ( * )( lua_State* )>( GetProcAddress( lua, "lua_gettop" ) );
    static auto type = reinterpret_cast<int ( * )( lua_State*, int )>( GetProcAddress( lua, "lua_type" ) );
    static auto toboolean = reinterpret_cast<int ( * )( lua_State*, int )>( GetProcAddress( lua, "lua_toboolean" ) );
    static auto tolstring = reinterpret_cast<const char* ( * )( lua_State*, int, size_t* )>( GetProcAddress( lua, "lua_tolstring" ) );
    for ( int i = 1, n = top( L ); i <= n; ++i ) {
        const char* text = tolstring( L, i, nullptr );
        if ( !text ) text = type( L, i ) == 1 ? ( toboolean( L, i ) ? "true" : "false" ) : type( L, i ) == 0 ? "nil" : "?";
        std::printf( "%s%s", i > 1 ? "\t" : "", text );
    }
    std::puts( "" );
    return 0;
}

int main( int argc, char** argv )
{
    if ( argc < 4 ) {
        std::puts( "usage: consuite_harness <GarrysMod dir> <module.dll> <script.lua>" );
        return 2;
    }
    setvbuf( stdout, nullptr, _IONBF, 0 );
    char gameDir[MAX_PATH], binDir[MAX_PATH], luaPath[MAX_PATH], modulePath[MAX_PATH]; // normalises forward slashes
    GetFullPathNameA( argv[1], MAX_PATH, gameDir, nullptr );
    std::snprintf( binDir, MAX_PATH, "%s\\bin\\win64", gameDir );
    std::snprintf( luaPath, MAX_PATH, "%s\\garrysmod\\bin\\win64\\lua_shared.dll", gameDir );
    GetFullPathNameA( argv[2], MAX_PATH, modulePath, nullptr );
    SetDllDirectoryA( binDir );
    HMODULE lua = LoadLibraryA( luaPath );
    HMODULE module = LoadLibraryA( modulePath );
    if ( !lua || !module ) {
        std::printf( "load failed: lua_shared=%p module=%p error=%lu\n", (void*)lua, (void*)module, GetLastError() );
        return 1;
    }

#define LUA( ret, name, ... ) auto name = reinterpret_cast<ret ( * )( __VA_ARGS__ )>( GetProcAddress( lua, #name ) )
    LUA( lua_State*, luaL_newstate, void );
    LUA( void, luaL_openlibs, lua_State* );
    LUA( int, luaL_loadfile, lua_State*, const char* );
    LUA( int, lua_pcall, lua_State*, int, int, int );
    LUA( const char*, lua_tolstring, lua_State*, int, size_t* );
    LUA( void, lua_pushcclosure, lua_State*, int ( * )( lua_State* ), int );
    LUA( void, lua_setfield, lua_State*, int, const char* );
    auto open = reinterpret_cast<int ( * )( lua_State* )>( GetProcAddress( module, "gmod13_open" ) );
    auto close = reinterpret_cast<int ( * )( lua_State* )>( GetProcAddress( module, "gmod13_close" ) );

    int status = 0;
    for ( int left = argc > 4 ? atoi( argv[4] ) : 1; left > 0 && !status; --left ) {
        lua_State* L = luaL_newstate();
        luaL_openlibs( L );
        lua_pushcclosure( L, SleepMs, 0 );
        lua_setfield( L, -10002, "sleep" );
        lua_pushcclosure( L, ReadFileText, 0 );
        lua_setfield( L, -10002, "readfile" );
        lua_pushcclosure( L, Print, 0 );
        lua_setfield( L, -10002, "print" );
        open( L );
        status = luaL_loadfile( L, argv[3] ) || lua_pcall( L, 0, 0, 0 );
        if ( status ) std::printf( "lua error: %s\n", lua_tolstring( L, -1, nullptr ) );
        close( L );
    }
    return status;
}
