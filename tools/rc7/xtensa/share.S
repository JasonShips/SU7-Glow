/* These OEM RPC formatters differ only by the method string and its length.
   Keep both original entries. a7 is unused until after method serialization
   and is local across each windowed call8/callx8. Use a spare stack word
   after the original 0x150 temporary, below the spill area, for the ack. */
.begin no-transform
.section .logstart,"ax"
    j for_log
.section .method,"ax"
    j choose_method
.section .length,"ax"
    mov.n a13, a7
.section .ack,"ax"
    l32i a11,a1,0x154
.section .shared,"ax"
    entry a1,384
    movi.n a7,12
    j common
for_log:
    movi.n a7,8
common:
    l32r a13,comma_pool
    j format_args
choose_method:
    l32r a12,log_pool
    l32r a8,log_ack_pool
    beqi a7,8,selected
    l32r a12,store_pool
    l32r a8,store_ack_pool
selected:
    s32i a8,a1,0x154
    j format_method
.end no-transform
