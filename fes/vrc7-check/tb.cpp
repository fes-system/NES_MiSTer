#include "Vvrc7_jt2413.h"
#include "verilated.h"
#include <cstdio>
#include <cstdlib>
int main(int argc,char**argv){
  Verilated::commandArgs(argc,argv);
  auto*m=new Vvrc7_jt2413; long end=atol(argv[1]);
  FILE*f=fopen("events.txt","r"); long et; int ep,ev; bool have=fscanf(f,"%ld %d %d",&et,&ep,&ev)==3;
  FILE*o=fopen("jt.txt","w");
  m->cen=1; m->reset=1; m->wr=0;
  for(int i=0;i<200;i++){m->clk=0;m->eval();m->clk=1;m->eval();}
  m->reset=0;
  for(long t=0;t<end;t++){
    m->wr=0;
    if(have && et<=t){ m->wr=1; m->a=ep; m->din=ev; have=fscanf(f,"%ld %d %d",&et,&ep,&ev)==3; }
    m->clk=0; m->eval(); m->clk=1; m->eval();
    static int ps=0; if(m->sample && !ps) fprintf(o,"%d\n",(int)(int16_t)m->snd); ps=m->sample;
  }
  delete m; return 0;
}
