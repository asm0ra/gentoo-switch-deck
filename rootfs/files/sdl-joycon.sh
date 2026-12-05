# Joy-Con layout (pair from joycond, "Nintendo Switch Combined Joy-Cons") for SDL programs, by position like Xbox:
# bottom button = A, right = B, left = X, top = Y. Codes captured on a Switch (switchroot 4.9 kernel:
# A=BTN_EAST, B=BTN_SOUTH, X=BTN_NORTH, Y=BTN_WEST, Capture=BTN_Z, Home=BTN_MODE, right stick = ABS_RX/RY).
# The standard SDL mapping for this device mixed up buttons in Moonlight.
SDL_JOYCON_MAP="a:b0,b:b1,x:b3,y:b2,back:b9,start:b10,guide:b11,misc1:b4,leftshoulder:b5,rightshoulder:b6,lefttrigger:b7,righttrigger:b8,leftstick:b12,rightstick:b13,dpup:b14,dpdown:b15,dpleft:b16,dpright:b17,leftx:a0,lefty:a1,rightx:a2,righty:a3,platform:Linux,"
export SDL_GAMECONTROLLERCONFIG="06004cfc7e0500000820000000000000,Nintendo Switch Combined Joy-Cons (positional),${SDL_JOYCON_MAP}
060000007e0500000820000000000000,Nintendo Switch Combined Joy-Cons (positional),${SDL_JOYCON_MAP}"
export SDL_GAMECONTROLLER_USE_BUTTON_LABELS=0
unset SDL_JOYCON_MAP
