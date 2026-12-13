station_info = 0x40161a5c;
new_socket = 0x401a6748;
bind_socket = 0x401a621c;
read_udp = 0x401a6494;
write_udp = 0x401a6584;
close_socket = 0x401a62c0;
swap_ip = 0x401a6fe0;
take_event = 0x400914c0;
net = 0x3ffc1554;
lamp_on = 0x40104c24;
lamp_off = 0x40104bfc;
studio = 0x3ffc15f4;
allocate_zero = 0x400969e8;
app_enabled = 0x400fe1a8;
nv_open = 0x4015e15c;
nv_close = 0x4015e424;
nv_commit = 0x4015e2a0;
nv_set = 0x4015e300;
nv_get = 0x4015e410;
comma_pool = 0x401081f0;
log_pool = 0x401081f4;
store_pool = 0x40108214;
log_ack_pool = 0x40108200;
store_ack_pool = 0x40108218;
format_args = 0x4010f18a;
format_method = 0x4010f20f;
parked = 0x400fe168;
saved_color = 0x40100290;
stock_park = 0x40104a40;
read_bool = 0x40102e44;
ENTRY(select_color)
power_on = 0x401048fc;
clock_ms = 0x4010679c;
breath = 0x400fe0e8;
linked = 0x400fe224;
enqueue = 0x4010118c;
dispatch = 0x40100f5c;
stock_color = 0x40104bb4;
correct = 0x400ff56c;
get_slot = 0x400ffecc;
lookup = 0x40102bbc;
report = 0x40103915;
state = 0x3ffc1534;
SECTIONS {
  .poll 0x40105325 : { *(.poll) }
  .direct1 0x400febe7 : { *(.direct1) }
  .direct2 0x400fec1a : { *(.direct2) }
  .pixels 0x4010195a : { *(.pixels) }
  .check 0x40102cd9 : { *(.check) }
  .rgb 0x401038ee : { *(.rgb) }
  .consume 0x40105346 : { *(.consume) }
  .code 0x4010dbbc : { *(.literal .literal.* .side.literal) *(.text .text.*) }
  .power_setter 0x40102f14 : { *(.power_setter) }
  .side 0x4010ea40 : { *(.side) }
  .studio 0x401d4090 : { *(.studio.literal) *(.studio) }
  .logstart 0x4010f187 : { *(.logstart) }
  .method 0x4010f20c : { *(.method) }
  .length 0x4010f212 : { *(.length) }
  .ack 0x4010f28b : { *(.ack) }
  .shared 0x4010f2c8 : { *(.shared) }
  .nv 0x4010f2f0 : { *(.nv.literal) *(.nv) }
  .forbidden : { *(.rodata*) *(.data*) *(.bss*) *(.sdata*) }
  ASSERT(SIZEOF(.forbidden)==0, "unexpected data")
  ASSERT(SIZEOF(.code)<=0xa68, "exceeds test routine area")
}
