/* Stand-in OEM callbacks for host and WebAssembly tests only. */
#include "multi.c"
State state;
static U now,breathing,overridden,power=1,full,last_color,queued,dispatched,last_reason,corrected;
static B scratch[N*3+2],slot4,slot5;
U clock_ms(void){return now;}
U power_on(void){return power;}
U linked(void){return overridden;}
U breath(void){return breathing;}
U lookup(U s,U p){return (s<<8)|p;}
U enqueue(U g,U slot,U r){
    if(full || g || (slot!=4 && slot!=0))return 0;
    queued=r;
    return 1;
}
U dispatch(U g,U s,U r){dispatched=(g<<8)|s;last_reason=r;return 1;}
U stock_color(U r,U g,U b){last_color=(r<<16)|(g<<8)|b;return 1;}
void *get_slot(U g,U s){return !g&&s==4?&slot4:&slot5;}
U correct(B *frame,U n,B *out){
    corrected++;
    for(U i=0;i<n*3;i++)out[i]=frame[i];
    return n;
}
static B pixels[N*3+2];
void reset_sim(void){
    stop();state.seq=0;power=1;
    now=breathing=overridden=full=last_color=queued=dispatched=last_reason=corrected=0;
}
U press(U rgb,U when,U mode){
    now=when;breathing=mode;
    if(select_color(rgb)){
        receive(0,4,queued);
        queued=0;
    }
    return state.playing;
}
B *frame_at(U when){
    now=when;
    for(U i=0;i<N;i++){
        scratch[1+i*3]=last_color>>16;
        scratch[2+i*3]=last_color>>8;
        scratch[3+i*3]=last_color;
    }
    render(scratch+1,&slot4,pixels+1);
    return pixels+1;
}
