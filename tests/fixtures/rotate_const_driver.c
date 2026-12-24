/* Every constant rotate amount of every integer width (rotate_const.hir). */
#include <stdio.h>
#include <stdint.h>
uint8_t rotl8_0(uint8_t);
uint8_t rotl8_1(uint8_t);
uint8_t rotl8_3(uint8_t);
uint8_t rotl8_4(uint8_t);
uint8_t rotl8_7(uint8_t);
uint8_t rotl8_8(uint8_t);
uint8_t rotl8_11(uint8_t);
uint8_t rotl8_m1(uint8_t);
uint8_t rotr8_0(uint8_t);
uint8_t rotr8_1(uint8_t);
uint8_t rotr8_3(uint8_t);
uint8_t rotr8_4(uint8_t);
uint8_t rotr8_7(uint8_t);
uint8_t rotr8_8(uint8_t);
uint8_t rotr8_11(uint8_t);
uint8_t rotr8_m1(uint8_t);
uint16_t rotl16_0(uint16_t);
uint16_t rotl16_1(uint16_t);
uint16_t rotl16_3(uint16_t);
uint16_t rotl16_8(uint16_t);
uint16_t rotl16_15(uint16_t);
uint16_t rotl16_16(uint16_t);
uint16_t rotl16_19(uint16_t);
uint16_t rotl16_m1(uint16_t);
uint16_t rotr16_0(uint16_t);
uint16_t rotr16_1(uint16_t);
uint16_t rotr16_3(uint16_t);
uint16_t rotr16_8(uint16_t);
uint16_t rotr16_15(uint16_t);
uint16_t rotr16_16(uint16_t);
uint16_t rotr16_19(uint16_t);
uint16_t rotr16_m1(uint16_t);
uint32_t rotl32_0(uint32_t);
uint32_t rotl32_1(uint32_t);
uint32_t rotl32_3(uint32_t);
uint32_t rotl32_16(uint32_t);
uint32_t rotl32_31(uint32_t);
uint32_t rotl32_32(uint32_t);
uint32_t rotl32_35(uint32_t);
uint32_t rotl32_m1(uint32_t);
uint32_t rotr32_0(uint32_t);
uint32_t rotr32_1(uint32_t);
uint32_t rotr32_3(uint32_t);
uint32_t rotr32_16(uint32_t);
uint32_t rotr32_31(uint32_t);
uint32_t rotr32_32(uint32_t);
uint32_t rotr32_35(uint32_t);
uint32_t rotr32_m1(uint32_t);
uint64_t rotl64_0(uint64_t);
uint64_t rotl64_1(uint64_t);
uint64_t rotl64_3(uint64_t);
uint64_t rotl64_32(uint64_t);
uint64_t rotl64_63(uint64_t);
uint64_t rotl64_64(uint64_t);
uint64_t rotl64_67(uint64_t);
uint64_t rotl64_m1(uint64_t);
uint64_t rotr64_0(uint64_t);
uint64_t rotr64_1(uint64_t);
uint64_t rotr64_3(uint64_t);
uint64_t rotr64_32(uint64_t);
uint64_t rotr64_63(uint64_t);
uint64_t rotr64_64(uint64_t);
uint64_t rotr64_67(uint64_t);
uint64_t rotr64_m1(uint64_t);
int main(){uint64_t v[4]={0x8123456789abcdefull,0x1ull,0xffull,0xf0e1d2c3b4a59687ull};int n=0,bad=0;
for(int i=0;i<4;i++){uint8_t x=v[i]; uint8_t want=0?(uint8_t)(x<<0|x>>0):x; n++; if(rotl8_0(x)!=want){bad++;puts("rotl8_0");}}
for(int i=0;i<4;i++){uint8_t x=v[i]; uint8_t want=1?(uint8_t)(x<<1|x>>7):x; n++; if(rotl8_1(x)!=want){bad++;puts("rotl8_1");}}
for(int i=0;i<4;i++){uint8_t x=v[i]; uint8_t want=3?(uint8_t)(x<<3|x>>5):x; n++; if(rotl8_3(x)!=want){bad++;puts("rotl8_3");}}
for(int i=0;i<4;i++){uint8_t x=v[i]; uint8_t want=4?(uint8_t)(x<<4|x>>4):x; n++; if(rotl8_4(x)!=want){bad++;puts("rotl8_4");}}
for(int i=0;i<4;i++){uint8_t x=v[i]; uint8_t want=7?(uint8_t)(x<<7|x>>1):x; n++; if(rotl8_7(x)!=want){bad++;puts("rotl8_7");}}
for(int i=0;i<4;i++){uint8_t x=v[i]; uint8_t want=0?(uint8_t)(x<<0|x>>0):x; n++; if(rotl8_8(x)!=want){bad++;puts("rotl8_8");}}
for(int i=0;i<4;i++){uint8_t x=v[i]; uint8_t want=3?(uint8_t)(x<<3|x>>5):x; n++; if(rotl8_11(x)!=want){bad++;puts("rotl8_11");}}
for(int i=0;i<4;i++){uint8_t x=v[i]; uint8_t want=7?(uint8_t)(x<<7|x>>1):x; n++; if(rotl8_m1(x)!=want){bad++;puts("rotl8_m1");}}
for(int i=0;i<4;i++){uint8_t x=v[i]; uint8_t want=0?(uint8_t)(x<<0|x>>0):x; n++; if(rotr8_0(x)!=want){bad++;puts("rotr8_0");}}
for(int i=0;i<4;i++){uint8_t x=v[i]; uint8_t want=7?(uint8_t)(x<<7|x>>1):x; n++; if(rotr8_1(x)!=want){bad++;puts("rotr8_1");}}
for(int i=0;i<4;i++){uint8_t x=v[i]; uint8_t want=5?(uint8_t)(x<<5|x>>3):x; n++; if(rotr8_3(x)!=want){bad++;puts("rotr8_3");}}
for(int i=0;i<4;i++){uint8_t x=v[i]; uint8_t want=4?(uint8_t)(x<<4|x>>4):x; n++; if(rotr8_4(x)!=want){bad++;puts("rotr8_4");}}
for(int i=0;i<4;i++){uint8_t x=v[i]; uint8_t want=1?(uint8_t)(x<<1|x>>7):x; n++; if(rotr8_7(x)!=want){bad++;puts("rotr8_7");}}
for(int i=0;i<4;i++){uint8_t x=v[i]; uint8_t want=0?(uint8_t)(x<<0|x>>0):x; n++; if(rotr8_8(x)!=want){bad++;puts("rotr8_8");}}
for(int i=0;i<4;i++){uint8_t x=v[i]; uint8_t want=5?(uint8_t)(x<<5|x>>3):x; n++; if(rotr8_11(x)!=want){bad++;puts("rotr8_11");}}
for(int i=0;i<4;i++){uint8_t x=v[i]; uint8_t want=1?(uint8_t)(x<<1|x>>7):x; n++; if(rotr8_m1(x)!=want){bad++;puts("rotr8_m1");}}
for(int i=0;i<4;i++){uint16_t x=v[i]; uint16_t want=0?(uint16_t)(x<<0|x>>0):x; n++; if(rotl16_0(x)!=want){bad++;puts("rotl16_0");}}
for(int i=0;i<4;i++){uint16_t x=v[i]; uint16_t want=1?(uint16_t)(x<<1|x>>15):x; n++; if(rotl16_1(x)!=want){bad++;puts("rotl16_1");}}
for(int i=0;i<4;i++){uint16_t x=v[i]; uint16_t want=3?(uint16_t)(x<<3|x>>13):x; n++; if(rotl16_3(x)!=want){bad++;puts("rotl16_3");}}
for(int i=0;i<4;i++){uint16_t x=v[i]; uint16_t want=8?(uint16_t)(x<<8|x>>8):x; n++; if(rotl16_8(x)!=want){bad++;puts("rotl16_8");}}
for(int i=0;i<4;i++){uint16_t x=v[i]; uint16_t want=15?(uint16_t)(x<<15|x>>1):x; n++; if(rotl16_15(x)!=want){bad++;puts("rotl16_15");}}
for(int i=0;i<4;i++){uint16_t x=v[i]; uint16_t want=0?(uint16_t)(x<<0|x>>0):x; n++; if(rotl16_16(x)!=want){bad++;puts("rotl16_16");}}
for(int i=0;i<4;i++){uint16_t x=v[i]; uint16_t want=3?(uint16_t)(x<<3|x>>13):x; n++; if(rotl16_19(x)!=want){bad++;puts("rotl16_19");}}
for(int i=0;i<4;i++){uint16_t x=v[i]; uint16_t want=15?(uint16_t)(x<<15|x>>1):x; n++; if(rotl16_m1(x)!=want){bad++;puts("rotl16_m1");}}
for(int i=0;i<4;i++){uint16_t x=v[i]; uint16_t want=0?(uint16_t)(x<<0|x>>0):x; n++; if(rotr16_0(x)!=want){bad++;puts("rotr16_0");}}
for(int i=0;i<4;i++){uint16_t x=v[i]; uint16_t want=15?(uint16_t)(x<<15|x>>1):x; n++; if(rotr16_1(x)!=want){bad++;puts("rotr16_1");}}
for(int i=0;i<4;i++){uint16_t x=v[i]; uint16_t want=13?(uint16_t)(x<<13|x>>3):x; n++; if(rotr16_3(x)!=want){bad++;puts("rotr16_3");}}
for(int i=0;i<4;i++){uint16_t x=v[i]; uint16_t want=8?(uint16_t)(x<<8|x>>8):x; n++; if(rotr16_8(x)!=want){bad++;puts("rotr16_8");}}
for(int i=0;i<4;i++){uint16_t x=v[i]; uint16_t want=1?(uint16_t)(x<<1|x>>15):x; n++; if(rotr16_15(x)!=want){bad++;puts("rotr16_15");}}
for(int i=0;i<4;i++){uint16_t x=v[i]; uint16_t want=0?(uint16_t)(x<<0|x>>0):x; n++; if(rotr16_16(x)!=want){bad++;puts("rotr16_16");}}
for(int i=0;i<4;i++){uint16_t x=v[i]; uint16_t want=13?(uint16_t)(x<<13|x>>3):x; n++; if(rotr16_19(x)!=want){bad++;puts("rotr16_19");}}
for(int i=0;i<4;i++){uint16_t x=v[i]; uint16_t want=1?(uint16_t)(x<<1|x>>15):x; n++; if(rotr16_m1(x)!=want){bad++;puts("rotr16_m1");}}
for(int i=0;i<4;i++){uint32_t x=v[i]; uint32_t want=0?(uint32_t)(x<<0|x>>0):x; n++; if(rotl32_0(x)!=want){bad++;puts("rotl32_0");}}
for(int i=0;i<4;i++){uint32_t x=v[i]; uint32_t want=1?(uint32_t)(x<<1|x>>31):x; n++; if(rotl32_1(x)!=want){bad++;puts("rotl32_1");}}
for(int i=0;i<4;i++){uint32_t x=v[i]; uint32_t want=3?(uint32_t)(x<<3|x>>29):x; n++; if(rotl32_3(x)!=want){bad++;puts("rotl32_3");}}
for(int i=0;i<4;i++){uint32_t x=v[i]; uint32_t want=16?(uint32_t)(x<<16|x>>16):x; n++; if(rotl32_16(x)!=want){bad++;puts("rotl32_16");}}
for(int i=0;i<4;i++){uint32_t x=v[i]; uint32_t want=31?(uint32_t)(x<<31|x>>1):x; n++; if(rotl32_31(x)!=want){bad++;puts("rotl32_31");}}
for(int i=0;i<4;i++){uint32_t x=v[i]; uint32_t want=0?(uint32_t)(x<<0|x>>0):x; n++; if(rotl32_32(x)!=want){bad++;puts("rotl32_32");}}
for(int i=0;i<4;i++){uint32_t x=v[i]; uint32_t want=3?(uint32_t)(x<<3|x>>29):x; n++; if(rotl32_35(x)!=want){bad++;puts("rotl32_35");}}
for(int i=0;i<4;i++){uint32_t x=v[i]; uint32_t want=31?(uint32_t)(x<<31|x>>1):x; n++; if(rotl32_m1(x)!=want){bad++;puts("rotl32_m1");}}
for(int i=0;i<4;i++){uint32_t x=v[i]; uint32_t want=0?(uint32_t)(x<<0|x>>0):x; n++; if(rotr32_0(x)!=want){bad++;puts("rotr32_0");}}
for(int i=0;i<4;i++){uint32_t x=v[i]; uint32_t want=31?(uint32_t)(x<<31|x>>1):x; n++; if(rotr32_1(x)!=want){bad++;puts("rotr32_1");}}
for(int i=0;i<4;i++){uint32_t x=v[i]; uint32_t want=29?(uint32_t)(x<<29|x>>3):x; n++; if(rotr32_3(x)!=want){bad++;puts("rotr32_3");}}
for(int i=0;i<4;i++){uint32_t x=v[i]; uint32_t want=16?(uint32_t)(x<<16|x>>16):x; n++; if(rotr32_16(x)!=want){bad++;puts("rotr32_16");}}
for(int i=0;i<4;i++){uint32_t x=v[i]; uint32_t want=1?(uint32_t)(x<<1|x>>31):x; n++; if(rotr32_31(x)!=want){bad++;puts("rotr32_31");}}
for(int i=0;i<4;i++){uint32_t x=v[i]; uint32_t want=0?(uint32_t)(x<<0|x>>0):x; n++; if(rotr32_32(x)!=want){bad++;puts("rotr32_32");}}
for(int i=0;i<4;i++){uint32_t x=v[i]; uint32_t want=29?(uint32_t)(x<<29|x>>3):x; n++; if(rotr32_35(x)!=want){bad++;puts("rotr32_35");}}
for(int i=0;i<4;i++){uint32_t x=v[i]; uint32_t want=1?(uint32_t)(x<<1|x>>31):x; n++; if(rotr32_m1(x)!=want){bad++;puts("rotr32_m1");}}
for(int i=0;i<4;i++){uint64_t x=v[i]; uint64_t want=0?(uint64_t)(x<<0|x>>0):x; n++; if(rotl64_0(x)!=want){bad++;puts("rotl64_0");}}
for(int i=0;i<4;i++){uint64_t x=v[i]; uint64_t want=1?(uint64_t)(x<<1|x>>63):x; n++; if(rotl64_1(x)!=want){bad++;puts("rotl64_1");}}
for(int i=0;i<4;i++){uint64_t x=v[i]; uint64_t want=3?(uint64_t)(x<<3|x>>61):x; n++; if(rotl64_3(x)!=want){bad++;puts("rotl64_3");}}
for(int i=0;i<4;i++){uint64_t x=v[i]; uint64_t want=32?(uint64_t)(x<<32|x>>32):x; n++; if(rotl64_32(x)!=want){bad++;puts("rotl64_32");}}
for(int i=0;i<4;i++){uint64_t x=v[i]; uint64_t want=63?(uint64_t)(x<<63|x>>1):x; n++; if(rotl64_63(x)!=want){bad++;puts("rotl64_63");}}
for(int i=0;i<4;i++){uint64_t x=v[i]; uint64_t want=0?(uint64_t)(x<<0|x>>0):x; n++; if(rotl64_64(x)!=want){bad++;puts("rotl64_64");}}
for(int i=0;i<4;i++){uint64_t x=v[i]; uint64_t want=3?(uint64_t)(x<<3|x>>61):x; n++; if(rotl64_67(x)!=want){bad++;puts("rotl64_67");}}
for(int i=0;i<4;i++){uint64_t x=v[i]; uint64_t want=63?(uint64_t)(x<<63|x>>1):x; n++; if(rotl64_m1(x)!=want){bad++;puts("rotl64_m1");}}
for(int i=0;i<4;i++){uint64_t x=v[i]; uint64_t want=0?(uint64_t)(x<<0|x>>0):x; n++; if(rotr64_0(x)!=want){bad++;puts("rotr64_0");}}
for(int i=0;i<4;i++){uint64_t x=v[i]; uint64_t want=63?(uint64_t)(x<<63|x>>1):x; n++; if(rotr64_1(x)!=want){bad++;puts("rotr64_1");}}
for(int i=0;i<4;i++){uint64_t x=v[i]; uint64_t want=61?(uint64_t)(x<<61|x>>3):x; n++; if(rotr64_3(x)!=want){bad++;puts("rotr64_3");}}
for(int i=0;i<4;i++){uint64_t x=v[i]; uint64_t want=32?(uint64_t)(x<<32|x>>32):x; n++; if(rotr64_32(x)!=want){bad++;puts("rotr64_32");}}
for(int i=0;i<4;i++){uint64_t x=v[i]; uint64_t want=1?(uint64_t)(x<<1|x>>63):x; n++; if(rotr64_63(x)!=want){bad++;puts("rotr64_63");}}
for(int i=0;i<4;i++){uint64_t x=v[i]; uint64_t want=0?(uint64_t)(x<<0|x>>0):x; n++; if(rotr64_64(x)!=want){bad++;puts("rotr64_64");}}
for(int i=0;i<4;i++){uint64_t x=v[i]; uint64_t want=61?(uint64_t)(x<<61|x>>3):x; n++; if(rotr64_67(x)!=want){bad++;puts("rotr64_67");}}
for(int i=0;i<4;i++){uint64_t x=v[i]; uint64_t want=1?(uint64_t)(x<<1|x>>63):x; n++; if(rotr64_m1(x)!=want){bad++;puts("rotr64_m1");}}
printf("rotate_const: %d checks, %d failures\n",n,bad);return bad;}
