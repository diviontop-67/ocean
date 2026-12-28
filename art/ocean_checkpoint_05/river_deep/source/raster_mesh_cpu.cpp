// Offline original geometry rasterizer: exact source mesh positions/normals,
// perspective clipping, depth, directional soft shadow map, translucent alpha.
// Result is a source-art preview, not native or physically traced material QA.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <iostream>
#include <limits>
#include <vector>
using namespace std;
struct V{float x=0,y=0,z=0; V operator+(V a)const{return{x+a.x,y+a.y,z+a.z};}V operator-(V a)const{return{x-a.x,y-a.y,z-a.z};}V operator*(float a)const{return{x*a,y*a,z*a};}V operator/(float a)const{return *this*(1/a);}};
float dot(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}V cross(V a,V b){return{a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}V unit(V a){return a/max(1e-8f,sqrtf(dot(a,a)));}V mul(V a,V b){return{a.x*b.x,a.y*b.y,a.z*b.z};}V clampV(V a){return{clamp(a.x,0.f,1.f),clamp(a.y,0.f,1.f),clamp(a.z,0.f,1.f)};}
struct Basis{V r,u,f;V to(V p)const{return{dot(p,r),dot(p,u),dot(p,f)};}};
Basis basis(V from,V to){V f=unit(to-from),r=unit(cross(f,{0,1,0}));return{r,unit(cross(r,f)),f};}
struct Tri{V p[3],n[3],col; float alpha;V em;};
struct Vert{V p,n,c;};
struct Pixel{float x,y,z;};
template<class F> void raster(const Pixel *p,int W,int H,F out) {
 int x0=max(0,(int)floorf(min({p[0].x,p[1].x,p[2].x}))),x1=min(W-1,(int)ceilf(max({p[0].x,p[1].x,p[2].x})));
 int y0=max(0,(int)floorf(min({p[0].y,p[1].y,p[2].y}))),y1=min(H-1,(int)ceilf(max({p[0].y,p[1].y,p[2].y})));
 if(x1<x0||y1<y0)return;
 float den=(p[1].y-p[2].y)*(p[0].x-p[2].x)+(p[2].x-p[1].x)*(p[0].y-p[2].y);
 if(abs(den)<1e-8)return;
 for(int y=y0;y<=y1;y++)for(int x=x0;x<=x1;x++){
  float xx=x+.5f,yy=y+.5f;
  float a=((p[1].y-p[2].y)*(xx-p[2].x)+(p[2].x-p[1].x)*(yy-p[2].y))/den;
  float b=((p[2].y-p[0].y)*(xx-p[2].x)+(p[0].x-p[2].x)*(yy-p[2].y))/den,c=1-a-b;
  if(a>=-1e-5&&b>=-1e-5&&c>=-1e-5)out(x,y,a,b,c);
 }
}
vector<Vert> clip(const array<Vert,3>& p){
 vector<Vert> o;Vert a=p[2];bool ia=a.c.z>=.12f;
 for(auto b:p){bool ib=b.c.z>=.12f;if(ia!=ib){float t=(.12f-a.c.z)/(b.c.z-a.c.z);Vert q{a.p+(b.p-a.p)*t,a.n+(b.n-a.n)*t,a.c+(b.c-a.c)*t};q.c.z=.12f;o.push_back(q);}if(ib)o.push_back(b);a=b;ia=ib;}return o;
}
int main(int argc,char**argv){
 if(argc<13){cerr<<"args";return 1;}ifstream in(argv[1],ios::binary);uint32_t count=0;in.read((char*)&count,4);if(!count||count>2000000)return 2;
 vector<Tri>T(count);for(auto &t:T){float a[25];in.read((char*)a,100);for(int i=0;i<3;i++){t.p[i]={a[i*3],a[i*3+1],a[i*3+2]};t.n[i]={a[9+i*3],a[10+i*3],a[11+i*3]};}t.col={a[18],a[19],a[20]};t.alpha=a[21];t.em={a[22],a[23],a[24]};}if(!in)return 3;
 V eye{stof(argv[3]),stof(argv[4]),stof(argv[5])},tar{stof(argv[6]),stof(argv[7]),stof(argv[8])};float hfov=stof(argv[9]);int W=stoi(argv[10]),H=stoi(argv[11]);bool interior=stoi(argv[12]);if(W<16||H<16||W>4096||H>4096)return 4;
 V sun=unit({eye.x<0?-.45f:.45f,.80f,-.47f}),center{};for(auto&t:T)for(auto p:t.p)center=center+p;center=center/(count*3.f);
 Basis sb=basis(center+sun*70,center);V lo{1e8,1e8,1e8},hi{-1e8,-1e8,-1e8};
 for(auto&t:T)for(auto p:t.p){V q=sb.to(p-center);lo={min(lo.x,q.x),min(lo.y,q.y),min(lo.z,q.z)};hi={max(hi.x,q.x),max(hi.y,q.y),max(hi.z,q.z)};}lo.x-=6;hi.x+=6;lo.y-=6;hi.y+=6;
 const int N=1024;float sx=(N-1)/(hi.x-lo.x),sy=(N-1)/(hi.y-lo.y);vector<float>sd(N*N,1e8);
 auto shadowCoord=[&](V p){V v=sb.to(p-center);return Pixel{(v.x-lo.x)*sx,(v.y-lo.y)*sy,v.z};};
 for(auto&t:T){if(t.alpha<.98)continue;Pixel p[3];for(int j=0;j<3;j++)p[j]=shadowCoord(t.p[j]);raster(p,N,N,[&](int x,int y,float a,float b,float c){float z=a*p[0].z+b*p[1].z+c*p[2].z;auto&d=sd[y*N+x];d=min(d,z);});}
 if(!interior){V c{.55,.61,.58};Tri a{{{-160,-.251,-160},{160,-.251,160},{160,-.251,-160}},{{0,1,0},{0,1,0},{0,1,0}},c,1,{0,0,0}},b{{{-160,-.251,-160},{-160,-.251,160},{160,-.251,160}},{{0,1,0},{0,1,0},{0,1,0}},c,1,{0,0,0}};T.push_back(a);T.push_back(b);}
 Basis cb=basis(eye,tar);float foc=W/(2*tanf(hfov*3.14159265f/360));vector<V>C(W*H,{.34,.49,.53});vector<float>depth(W*H,1e8);V fill=unit({.41,.60,.69});
 vector<pair<float,int>>op,tr;for(size_t i=0;i<T.size();i++){float z=0;for(auto p:T[i].p)z+=cb.to(p-eye).z/3;if(T[i].alpha<.98)tr.push_back({z,(int)i});else op.push_back({z,(int)i});}sort(op.begin(),op.end());sort(tr.rbegin(),tr.rend());
 auto draw=[&](int id,bool opaque){const Tri&t=T[id];array<Vert,3>vs;for(int i=0;i<3;i++)vs[i]={t.p[i],t.n[i],cb.to(t.p[i]-eye)};auto poly=clip(vs);if(poly.size()<3)return;
 for(size_t k=1;k+1<poly.size();k++){Vert v[3]={poly[0],poly[k],poly[k+1]};Pixel s[3];for(int i=0;i<3;i++)s[i]={W*.5f+foc*v[i].c.x/v[i].c.z,H*.5f-foc*v[i].c.y/v[i].c.z,v[i].c.z};
 raster(s,W,H,[&](int x,int y,float a,float b,float c){
 float aa=a/s[0].z,bb=b/s[1].z,cc=c/s[2].z,z=1/(aa+bb+cc);int idx=y*W+x;if(z>=depth[idx]-.00001)return;aa*=z;bb*=z;cc*=z;
 V p=v[0].p*aa+v[1].p*bb+v[2].p*cc,n=unit(v[0].n*aa+v[1].n*bb+v[2].n*cc);float key=max(0.f,dot(n,sun)),fd=max(0.f,dot(n,fill)),up=max(0.f,n.y),sh=1;
 Pixel q=shadowCoord(p);int ix=(int)roundf(q.x),iy=(int)roundf(q.y);if(ix>=1&&iy>=1&&ix<N-1&&iy<N-1){const int dx[]={0,-1,1,0,0,1,-1},dy[]={0,0,0,-1,1,1,-1};float sum=0;for(int j=0;j<7;j++)sum+=q.z<=sd[(iy+dy[j])*N+ix+dx[j]]+.095f;sh=sum/7;}
 V light;if(interior)light=V{1,.96,.89}*(.56+.13*up+.15*fd+.18*key*sh);else light=V{.90,.97,1.05}*(.42+.12*up+.15*fd)+V{1.10,.95,.80}*(key*sh*.58);
 V color=clampV(mul(t.col,light)+t.em*.50);if(opaque){C[idx]=color;depth[idx]=z;}else C[idx]=C[idx]*(1-t.alpha)+color*t.alpha;
 });}};
 for(auto p:op)draw(p.second,true);for(auto p:tr)draw(p.second,false);
 auto conv=[](float x){x=clamp(x,0.f,1.f);return (unsigned char)clamp(roundf((x<=.0031308f?x*12.92f:1.055f*powf(x,1/2.4f)-.055f)*255),0.f,255.f);};
 ofstream out(argv[2],ios::binary);out<<"P6\n"<<W<<" "<<H<<"\n255\n";for(auto p:C){unsigned char a[3]={conv(p.x),conv(p.y),conv(p.z)};out.write((char*)a,3);}return !out;
}
