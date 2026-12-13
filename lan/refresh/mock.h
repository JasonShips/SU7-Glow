U parked(void){return power;}
static U restarts;
U read_bool(void *input,B *on){
    if(!input)return 0;
    *on=*(B*)input;
    return 1;
}
U stock_park(U on){
    assert(on==1);
    ++restarts;
    power=1;
    return receive(0,4,0);
}
U saved_color(U group,U slot){assert(!group && !slot);return last_color;}
