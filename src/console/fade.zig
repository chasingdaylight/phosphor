//! The show that `fade` plays: the picture goes dark in a second, then
//! all shows are stopped and everything is as at the start.

pub const show =
    \\ show message 'starting fade out' /t 1
    \\ set brightness 0 /until +1
    \\+1 stop
    \\ reset
    \\ dials 1
    \\ dials 2
    \\ init bodies
    \\ show message 'fade, stop, & reset completed' /t 1
    \\ end
;
