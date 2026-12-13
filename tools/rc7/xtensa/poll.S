.begin no-transform
.section .poll,"ax"
    call8 glow_wait
    or a1,a1,a1
.end no-transform
