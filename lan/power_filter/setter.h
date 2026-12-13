/* Bench variant. Keep the original read callback, POWER reports, shared
   lamp_off routine and all local callers. Only this 3.10 setter changes.
   OEM dispatcher: -1 refuses the write, 2 means no change, 1 means applied. */
#ifndef GLOW_HOST
__attribute__((section(".power_setter"),noinline))
#endif
int filtered_power(void *request){
    B on;
    if(!read_bool(request,&on) || on>1)return -1;
    if(!on)return power_on()?-1:2;
    stop();
    if(power_on())return 2;
    lamp_on(20);
    return 1;
}
