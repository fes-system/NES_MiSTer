#include <stdio.h>
#include <stdint.h>
#include "opll.h"
int main(int argc,char**argv){
  static opll_t chip; OPLL_Reset(&chip, opll_type_ds1001);
  FILE*f=fopen("events.txt","r"); long et; int ep,ev; int have=fscanf(f,"%ld %d %d",&et,&ep,&ev)==3;
  long end=atol(argv[1]); FILE*o=fopen("nuked.txt","w");
  int32_t buf[2]; long acc=0; int n=0;
  for(long t=0;t<end;t+=4){
    while(have && et<=t){ OPLL_Write(&chip,ep,ev); have=fscanf(f,"%ld %d %d",&et,&ep,&ev)==3; }
    OPLL_Clock(&chip,buf); acc+=buf[0];
    if(++n==18){ fprintf(o,"%ld\n",acc); acc=0; n=0; }
  }
  return 0;
}
