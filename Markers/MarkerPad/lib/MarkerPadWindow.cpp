// MarkerPad native view. Build with x64 MSVC (see build instructions).
// This process owns only the editor. It never loads into REAPER, polls the
// keyboard outside its own controls, or opens the project or settings files.
#define UNICODE
#define _UNICODE
#define NOMINMAX
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <windowsx.h>
#include <commdlg.h>
#include <commctrl.h>
#include <shellapi.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <string>
#include <vector>
#include <sstream>
#include <cstdlib>
#pragma comment(lib,"user32.lib")
#pragma comment(lib,"gdi32.lib")
#pragma comment(lib,"comdlg32.lib")
#pragma comment(lib,"comctl32.lib")
#pragma comment(lib,"shell32.lib")
#pragma comment(linker,"/manifestdependency:\"type='win32' name='Microsoft.Windows.Common-Controls' version='6.0.0.0' processorArchitecture='*' publicKeyToken='6595b64144ccf1df' language='*'\"")

using std::string;
using std::wstring;
using std::to_wstring;
using std::min;
using std::max;
using std::array;
using std::vector;

namespace {
constexpr int W=568,H=302, BG=0x292a2e, FG=0xf0f0f2, SUB=0xc7c8ce, DIM=0xa4a6ae, DARK=0x191a1d, FOCUS=0xa9b8ea;
constexpr int swatches[16] = {
  0x9B79D1,0xCC73C4,0xE779A4,0xE75C67,0xF08350,0xFFB940,0xEAD65B,0xBAD66B,
  0x75BD74,0x49C6A1,0x59C5D6,0x609DE0,0x747ED1,0xE4E4E4,0x92949A,0x15161A
};
constexpr char code[]="0123456789ABCDEF";
int color(int c){return RGB((c>>16)&255,(c>>8)&255,c&255);}
wstring wide(const string &s){
  int n=MultiByteToWideChar(CP_UTF8,0,s.data(),(int)s.size(),nullptr,0);
  wstring w(n,0);
  if(n)MultiByteToWideChar(CP_UTF8,0,s.data(),(int)s.size(),w.data(),n);
  return w;
}
string hex(const wstring& w){
  int n=WideCharToMultiByte(CP_UTF8,0,w.data(),(int)w.size(),nullptr,0,nullptr,nullptr);
  string bytes(n,0),out;
  if(n)WideCharToMultiByte(CP_UTF8,0,w.data(),(int)w.size(),bytes.data(),n,nullptr,nullptr);
  for(unsigned char c:bytes){out+=code[c>>4];out+=code[c&15];}
  return out;
}
wstring value(HWND h){
  wstring s(GetWindowTextLengthW(h)+1,0);
  int n=GetWindowTextW(h,s.data(),int(s.size()));
  s.resize(n);
  return s;
}
struct Slot {
  bool used=false;
  int rgb=-1;
  wstring name;
  void parse(const string& s){
    auto pos=s.find('|'); if(pos==string::npos)return;
    used=true;
    rgb=s.substr(0,pos)=="default"?-1:(int)strtol(s.substr(0,pos).c_str(),nullptr,16);
    string u;
    for(size_t i=pos+1;i+1<s.size();i+=2)u+=char(strtol(s.substr(i,2).c_str(),nullptr,16));
    name=wide(u);
  }
  wstring label() const {return !used?L"空预设":name.empty()?L"无名称":name;}
};
struct Pipe {
  HANDLE file=INVALID_HANDLE_VALUE;
  wstring path;
  bool open(const wchar_t *p){
    path=p;
    auto name=path.substr(path.find_last_of(L"\\/")+1);
    if(name.size()!=46 || name.substr(0,10)!=L"MarkerPad-" || name.substr(42)!=L".tmp")return false;
    if(name.substr(10,32).find_first_not_of(L"0123456789abcdefABCDEF")!=wstring::npos)return false;
    file=CreateFileW(p,GENERIC_READ|GENERIC_WRITE,FILE_SHARE_READ|FILE_SHARE_WRITE,nullptr,OPEN_EXISTING,FILE_ATTRIBUTE_TEMPORARY,nullptr);
    return file!=INVALID_HANDLE_VALUE;
  }
  string read(int pos,DWORD cap){
    string buf(cap,0); DWORD n=0;
    SetFilePointer(file,pos,nullptr,FILE_BEGIN);
    if(!ReadFile(file,buf.data(),cap,&n,nullptr))return {};
    buf.resize(n);return buf;
  }
  void send(int pos,const string& s){
    DWORD n=0;SetFilePointer(file,pos,nullptr,FILE_BEGIN);
    WriteFile(file,s.data(),(DWORD)s.size(),&n,nullptr);
  }
  ~Pipe(){if(file!=INVALID_HANDLE_VALUE)CloseHandle(file);}
} pipe;
HWND win=nullptr,host=nullptr,nameEdit=nullptr,numEdit=nullptr;
HFONT regular,small,brand,strong,mono;
HBRUSH fieldBrush;
HDC cache=nullptr;
HBITMAP bmp=nullptr;
HGDIOBJ oldBmp=nullptr;
array<Slot,6> slots;
Slot start,draft;
int chosen=0,active=0,markerId=-1,hot=0,held=0;
char pending=0;
bool locked=true, moving=false,dirty=true,menuOpen=false,armed=false;
double scale=1;
wstring stamp,notice;
ULONGLONG expires=0,initialFocus=0;
int noticeColor=FOCUS;
int moveCount=0,movePaints=0,moveBuilds=0;
int px(double n){return (int)std::lround(n*scale);}
RECT rc(int x,int y,int w,int h){return {px(x),px(y),px(x+w),px(y+h)};}
HFONT face(int size,int weight=FW_NORMAL,const wchar_t *font=L"Microsoft YaHei UI"){
  return CreateFontW(-px(size),0,0,0,weight,0,0,0,DEFAULT_CHARSET,OUT_DEFAULT_PRECIS,CLIP_DEFAULT_PRECIS,CLEARTYPE_QUALITY,DEFAULT_PITCH,font);
}
void box(int x,int y,int w,int h,int fill,int edge=-1,int radius=0){
  auto a=rc(x,y,w,h);
  auto pen=CreatePen(PS_SOLID,1,color(edge<0?fill:edge));
  auto brush=CreateSolidBrush(color(fill));
  auto op=SelectObject(cache,pen);auto ob=SelectObject(cache,brush);
  if(radius)RoundRect(cache,a.left,a.top,a.right,a.bottom,px(radius*2),px(radius*2));
  else Rectangle(cache,a.left,a.top,a.right,a.bottom);
  SelectObject(cache,op);SelectObject(cache,ob);DeleteObject(pen);DeleteObject(brush);
}
void line(double x,double y,double x1,double y1,int c,double width=.8){
  auto p=CreatePen(PS_SOLID,max(1,px(width)),color(c));auto old=SelectObject(cache,p);
  MoveToEx(cache,px(x),px(y),nullptr);LineTo(cache,px(x1),px(y1));
  SelectObject(cache,old);DeleteObject(p);
}
void text(int x,int y,int w,int h,const wstring& s,int c,HFONT font,UINT align=DT_LEFT){
  auto a=rc(x,y,w,h);auto old=SelectObject(cache,font);
  SetTextColor(cache,color(c));SetBkMode(cache,TRANSPARENT);
  DrawTextW(cache,s.c_str(),(int)s.size(),&a,align|DT_SINGLELINE|DT_VCENTER|DT_NOPREFIX|DT_END_ELLIPSIS);
  SelectObject(cache,old);
}
void invalidate(){
  dirty=true;
  if(win && !moving)InvalidateRect(win,nullptr,FALSE);
}
void info(const wstring& s,int c=FOCUS){
  notice=s;expires=GetTickCount64()+2450;noticeColor=c;invalidate();
}
enum Hit {Close=1,Time,Clear,Custom,Combo,Save,Cancel,OK,Swatch=20};
int swatchX(int i){return 72+i%8*25+(i>=8?210:0);}
int hit(int x,int y){
  if(y>=5 && y<=40){if(x>=W-41)return Close;if(x>=W-211 && x<W-46)return Time;}
  if(y>=112 && y<143){
    for(int i=0;i<16;i++){int d=x-swatchX(i);if(d>=-1&&d<24)return Swatch+i;}
    if(x>=489&&x<=516)return Clear;
    if(x>=519&&x<=548)return Custom;
  }
  if(y>=197 && y<=229){if(x>=72&&x<=424)return Combo;if(x>=436&&x<=544)return Save;}
  if(y>=258 && y<=289){if(x>=349&&x<=427)return Cancel;if(x>=436&&x<=544)return OK;}
  return 0;
}
void button(int id,int x,int y,int w,int h,const wstring& s){
  const bool ok=id==OK;
  int fill=ok?(held==id?0x9fafdC:hot==id?0xCFDAFA:0xB9C7EF):(held==id?0x303136:hot==id?0x494c54:0x3b3d43);
  box(x,y,w,h,fill,ok?fill:0x525359,3);text(x,y,w,h,s,ok?0x182034:FG,regular,DT_CENTER);
}
void paintClock(){
  auto bg=hot==Time?0x363940:0x212226;
  box(W-212,6,166,34,bg,bg,4);
  int c=locked?SUB:0x77dbb5;
  int l=stamp.size()<=9?394:367;
  text(l+20,6,W-56-l-20,34,stamp,locked?0xd1d5df:c,mono,DT_RIGHT);
  if(locked){
    box(l+1,15,10,12,c,c,4);box(l+3,17,6,9,bg,bg,3);
  }else{
    box(l+5,12,11,12,c,c,4);box(l+7,14,7,10,bg,bg,3);box(l+10,18,7,6,bg);
  }
  box(l,21,12,10,c,c,2);box(l+5,24,2,4,BG);
}
void render(){
  if(moving)++moveBuilds;
  dirty=false;
  box(0,0,W,H,BG,0x515258);
  box(1,1,W-2,44,0x212226);
  line(1,45,W-1,45,0x121316);line(1,46,W-1,46,0x393a3f);
  text(24,1,79,44,markerId<0?L"新建标记":L"编辑标记",FG,strong);
  line(104,16,104,30,0x505158);text(118,1,134,44,L"MarkerPad",DIM,brand);
  paintClock();
  if(hot==Close)box(W-40,9,28,28,0x44464d,-1,3);
  line(W-31,18,W-21,28,SUB,1.3);line(W-31,28,W-21,18,SUB,1.3);
  text(24,64,46,32,L"名称",SUB,regular);
  text(430,64,43,32,L"编号",SUB,regular);
  box(72,64,336,32,DARK,GetFocus()==nameEdit?FOCUS:0x505157,3);
  box(474,64,70,32,DARK,GetFocus()==numEdit?FOCUS:0x505157,3);
  text(24,111,46,32,L"颜色",SUB,regular);
  bool custom=draft.rgb>=0;
  for(int i=0;i<16;i++){
    int x=swatchX(i);
    if(draft.rgb==swatches[i]){
      custom=false;
      box(x-2,114,26,27,FG,FG,3);box(x-1,115,24,25,BG,BG,2);
    }else if(hot==Swatch+i)box(x-1,115,24,25,SUB,SUB,2);
    box(x,116,22,23,swatches[i],-1,2);
    if(draft.rgb==swatches[i]){
      int c=i==15?FG:0x1b1922;
      line(x+6,127,x+10,131,c,2);line(x+10,131,x+16,123,c,2);
    }
  }
  if(draft.rgb<0||custom){
    int x=custom?522:492;
    box(x-2,114,26,27,FG,FG,3);box(x-1,115,24,25,BG,BG,2);
  }
  box(492,116,22,23,0x202124,hot==Clear?FG:0x696b74,2);
  line(497,134,509,121,SUB,1.4);
  box(522,116,22,23,custom?draft.rgb:0x3d3e45,hot==Custom?FG:0x696b74,2);
  int c=draft.rgb;
  int dot=custom&&((c>>16)*3+((c>>8)&255)*6+(c&255))>1360?DARK:FG;
  for(int i=-1;i<=1;i++)box(532+5*i,127,2,2,dot);
  for(int x:{72,282}){
    line(x,149,x,153,0x494a4f);line(x,153,x+54,153,0x494a4f);
    line(x+143,153,x+196,153,0x494a4f);line(x+196,149,x+196,153,0x494a4f);
    text(x+51,144,95,20,x==72?L"Ctrl + 1–8":L"Alt + 1–8",DIM,small,DT_CENTER);
  }
  text(488,144,30,20,L"默认",DIM,small,DT_CENTER);text(518,144,30,20,L"自选",DIM,small,DT_CENTER);
  line(24,179,W-24,179,0x44464b);
  text(24,197,46,32,L"预设",SUB,regular);
  box(72,197,353,32,DARK,0x505157,3);
  text(84,197,27,32,L"0"+to_wstring(chosen+1),SUB,mono);
  line(115,205,115,221,0x44464b);
  const Slot& s=slots[chosen];
  if(s.used)box(129,207,12,12,s.rgb<0?DIM:s.rgb,0x777980,2);
  int x=s.used?151:129;
  text(x,197,385-x,32,s.label(),s.used?FG:DIM,regular);
  box(393,198,31,30,hot==Combo?0x51545c:0x3b3d43);
  for(int i=0;i<6;i++)line(403+i,211+i,414-i,211+i,SUB,1);
  button(Save,436,197,108,32,L"保存预设");
  box(1,246,W-2,H-247,0x232428);
  line(1,245,W-1,245,0x17181b);line(1,246,W-1,246,0x3b3c41);
  if(!notice.empty()) text(24,254,318,38,notice,noticeColor,brand);
  else if(hot==Time)text(24,254,312,38,locked?L"点击解锁，跟随播放头或编辑光标":L"点击锁定当前时间",SUB,brand);
  else{
    text(24,254,125,38,L"Alt + 小键盘 Enter",SUB,brand);
    line(153,267,153,279,0x52535a);
    auto msg=slots[active].used?L"使用预设 0"+to_wstring(active+1)+L" 打点":L"保存预设后直接打点";
    text(168,254,177,38,msg,DIM,brand);
  }
  button(Cancel,349,258,78,31,L"取消");
  button(OK,436,258,108,31,markerId<0?L"插入标记":L"保存修改");
}

void request(char op){
  if(pending)return;
  auto number=value(numEdit);
  string n;
  for(auto digit:number){
    if(digit<L'0'||digit>L'9'){info(L"请输入有效编号。",0xff9988);return;}
    n+=static_cast<char>(digit);
  }
  char rgb[12]="default";
  if(draft.rgb>=0)sprintf_s(rgb,"%06X",draft.rgb);
  draft.used=true;draft.name=value(nameEdit);
  auto msg=string(1,op)+"|"+std::to_string(chosen+1)+"|"+rgb+"|"+n+"|"+hex(draft.name)+"\n";
  if(msg.size()>15500){info(L"名称过长，请缩短后重试。",0xff9988);return;}
  pending=op;
  pipe.send(256,msg);pipe.send(0,"W");
}
void tick(){
  auto data=pipe.read(0,3);
  if(data.size()!=3||data[2]=='!'||data[0]=='X'||!IsWindow(host)){
    DestroyWindow(win);return;
  }
  if(!armed && !(GetAsyncKeyState(VK_RETURN)&0x8000))armed=true;
  if(moving)return;
  if(initialFocus && GetTickCount64()>=initialFocus){
    // The second half of a double click can briefly return focus to the ruler.
    if(GetForegroundWindow()==host){
      SetForegroundWindow(win);SetFocus(nameEdit);SendMessageW(nameEdit,EM_SETSEL,0,-1);
    }
    initialFocus=0;
  }
  if(pending&&data[0]!='W'){
    if(data[0]=='K'){
      switch(pending){
      case 'S': slots[chosen]=draft;active=chosen;info(L"预设 0"+to_wstring(active+1)+L" 已保存");break;
      case 'P': active=chosen;info(L"已切换到预设 0"+to_wstring(active+1));break;
      case 'U': locked=false;info(L"正在跟随播放头或编辑光标",0x77dbb5);break;
      case 'L': locked=true;info(L"已固定到当前时间");break;
      }
    }else if(data[0]=='N'){
      info(L"编号无效或已占用，请换一个。",0xff9988);
      SetFocus(numEdit);SendMessageW(numEdit,EM_SETSEL,0,-1);
    }else info(L"未能保存，请检查名称和编号。",0xff9988);
    pending=0;
    pipe.send(0,"R");
  }
  if(!notice.empty() && GetTickCount64()>expires){notice.clear();invalidate();}
  if(!locked || data[0]=='K'){
    auto next=wide(pipe.read(16,47).c_str());
    if(next!=stamp && !next.empty()){
      stamp=next;
      if(!dirty)paintClock();
      auto a=rc(W-212,6,166,34);InvalidateRect(win,&a,FALSE);
    }
  }
}
void setDraft(const Slot& s){
  draft=s;SetWindowTextW(nameEdit,s.name.c_str());SendMessageW(nameEdit,EM_SETSEL,0,-1);
  SetFocus(nameEdit);invalidate();
}
void popup(){
  HMENU list=CreatePopupMenu();
  for(int i=0;i<6;i++)AppendMenuW(list,MF_OWNERDRAW,i+1,reinterpret_cast<LPCWSTR>((ULONG_PTR)(i+1)));
  POINT pt{px(72),px(230)};ClientToScreen(win,&pt);
  menuOpen=true;
  int idx=TrackPopupMenuEx(list,TPM_RETURNCMD|TPM_NONOTIFY|TPM_LEFTALIGN,pt.x,pt.y,win,nullptr);
  menuOpen=false;DestroyMenu(list);
  if(idx>=1 && idx<=6){
    chosen=idx-1;
    if(slots[chosen].used){ setDraft(slots[chosen]);request('P'); }
    else info(L"当前内容可另存到预设 0"+to_wstring(idx));
  }
}
void chooseColor(){
  static COLORREF custom[16]; static bool init=false;
  if(!init){for(int i=0;i<16;i++)custom[i]=color(swatches[i]);init=true;}
  CHOOSECOLORW cc{};cc.lStructSize=sizeof(cc);cc.hwndOwner=win;
  cc.rgbResult=color(draft.rgb<0?0xffb940:draft.rgb);
  cc.lpCustColors=custom;cc.Flags=CC_FULLOPEN|CC_RGBINIT|CC_SOLIDCOLOR;
  menuOpen=true;
  if(ChooseColorW(&cc)){draft.rgb=color(cc.rgbResult);notice.clear();}
  menuOpen=false;invalidate();
}
void act(int id){
  if(id==Cancel||id==Close){DestroyWindow(win);return;}
  if(pending)return;
  if(id>=Swatch && id<Swatch+16){draft.rgb=swatches[id-Swatch];notice.clear();}
  if(id==Clear){draft.rgb=-1;notice.clear();}
  if(id==Time)request(locked?'U':'L');
  if(id==Combo)popup();
  if(id==Custom)chooseColor();
  if(id==Save)request('S');
  if(id==OK)request('A');
  invalidate();
}
void tips(int id){
  if(hot!=id){hot=id;invalidate();}
}
void releaseCache(){
  if(cache){
    SelectObject(cache,oldBmp);DeleteObject(bmp);DeleteDC(cache);cache=nullptr;
    for(auto f:{regular,small,brand,strong,mono})DeleteObject(f);
    DeleteObject(fieldBrush);
  }
}
void layout(){
  releaseCache();
  HDC dc=GetDC(win);
  cache=CreateCompatibleDC(dc);bmp=CreateCompatibleBitmap(dc,px(W),px(H));
  oldBmp=SelectObject(cache,bmp); ReleaseDC(win,dc);
  regular=face(15);small=face(12);brand=face(13);strong=face(16,FW_BOLD);mono=face(17,FW_NORMAL,L"Consolas");
  fieldBrush=CreateSolidBrush(color(DARK));
  for(HWND h:{nameEdit,numEdit}){
    SendMessageW(h,WM_SETFONT,(WPARAM)regular,FALSE);
    SendMessageW(h,EM_SETMARGINS,EC_LEFTMARGIN|EC_RIGHTMARGIN,0);
    MoveWindow(h,px(h==nameEdit?82:484),px(70),px(h==nameEdit?316:51),px(22),TRUE);
  }
  invalidate();
}
LRESULT CALLBACK proc(HWND h,UINT msg,WPARAM w,LPARAM l){
  switch(msg){
    case WM_ERASEBKGND:return 1;
    case WM_NCHITTEST:{
      POINT p{GET_X_LPARAM(l),GET_Y_LPARAM(l)};ScreenToClient(h,&p);
      if(p.x<px(W-213) && p.y>=0 && p.y<px(46))return HTCAPTION;
      return HTCLIENT;
    }
    case WM_NCLBUTTONDBLCLK:return 0;
    case WM_ENTERSIZEMOVE:
      moving=true;moveCount=movePaints=moveBuilds=0;return 0;
    case WM_MOVING:++moveCount;return TRUE;
    case WM_EXITSIZEMOVE:{
      moving=false;
      // Per-dialog diagnostics for regression tests. No mouse positions or project data.
      pipe.send(96,std::to_string(moveCount)+" "+std::to_string(movePaints)+" "+std::to_string(moveBuilds)+"\n");
      invalidate();return 0;
    }
    case WM_DPICHANGED:{
      auto a=reinterpret_cast<RECT*>(l);scale=HIWORD(w)/96.;
      SetWindowPos(h,nullptr,a->left,a->top,px(W),px(H),SWP_NOACTIVATE|SWP_NOZORDER);
      if(cache)layout();
      return 0;
    }
    case WM_PAINT:{
      PAINTSTRUCT paint{};HDC dest=BeginPaint(h,&paint);
      if(cache){
        if(moving)++movePaints;
        if(dirty&&!moving)render();
        auto a=paint.rcPaint;
        BitBlt(dest,a.left,a.top,a.right-a.left,a.bottom-a.top,cache,a.left,a.top,SRCCOPY);
      }
      EndPaint(h,&paint);return 0;
    }
    case WM_COMMAND:
      if(HIWORD(w)==EN_SETFOCUS||HIWORD(w)==EN_KILLFOCUS)invalidate();
      if(HIWORD(w)==EN_CHANGE && !notice.empty()){notice.clear();invalidate();}
      return 0;
    case WM_CTLCOLOREDIT:{
      HDC dc=(HDC)w;SetTextColor(dc,color(FG));SetBkColor(dc,color(DARK));return (LRESULT)fieldBrush;
    }
    case WM_MOUSEMOVE:{
      TRACKMOUSEEVENT t={sizeof(t),TME_LEAVE,h,0};TrackMouseEvent(&t);
      tips(hit((int)(GET_X_LPARAM(l)/scale),(int)(GET_Y_LPARAM(l)/scale)));
      return 0;
    }
    case WM_MOUSELEAVE:tips(0);return 0;
    case WM_SETCURSOR:
      if(LOWORD(l)==HTCLIENT && hot){SetCursor(LoadCursor(nullptr,IDC_HAND));return TRUE;}break;
    case WM_LBUTTONDOWN:
      held=hit(int(GET_X_LPARAM(l)/scale),int(GET_Y_LPARAM(l)/scale));
      if(held){SetCapture(h);invalidate();}return 0;
    case WM_LBUTTONUP:{
      int id=held;held=0;
      if(GetCapture()==h)ReleaseCapture();
      if(id && id==hit(int(GET_X_LPARAM(l)/scale),int(GET_Y_LPARAM(l)/scale)))act(id);
      return 0;
    }
    case WM_CAPTURECHANGED:held=0;invalidate();return 0;
    case WM_MEASUREITEM:{
      auto m=(MEASUREITEMSTRUCT*)l;m->itemHeight=px(30);m->itemWidth=px(321);return TRUE;
    }
    case WM_DRAWITEM:{
      auto m=(DRAWITEMSTRUCT*)l;
      int n=(int)m->itemID-1;if(n<0||n>5)break;
      auto a=m->rcItem;auto dc=m->hDC;
      int bg=m->itemState&ODS_SELECTED?0x515d7d:n==chosen?0x414A63:0x25262a;
      auto brush=CreateSolidBrush(color(bg));FillRect(dc,&a,brush);DeleteObject(brush);
      auto old=SelectObject(dc,regular);SetBkMode(dc,TRANSPARENT);SetTextColor(dc,color(FG));
      a.left+=px(9);wstring no=L"0"+to_wstring(n+1);
      DrawTextW(dc,no.c_str(),-1,&a,DT_SINGLELINE|DT_VCENTER);
      if(slots[n].used){
        auto sw=RECT{a.left+px(32),a.top+px(9),a.left+px(44),a.top+px(21)};
        auto b=CreateSolidBrush(color(slots[n].rgb<0?DIM:slots[n].rgb));
        FillRect(dc,&sw,b);DeleteObject(b);
      }
      a.left+=px(56);a.right-=px(8);
      DrawTextW(dc,slots[n].label().c_str(),-1,&a,DT_SINGLELINE|DT_VCENTER|DT_END_ELLIPSIS|DT_NOPREFIX);
      SelectObject(dc,old);return TRUE;
    }
    case WM_TIMER:if(!menuOpen)tick();return 0;
    case WM_CLOSE:DestroyWindow(h);return 0;
    case WM_DESTROY:
      KillTimer(h,1);pipe.send(1,"D");PostQuitMessage(0);return 0;
  }
  return DefWindowProcW(h,msg,w,l);
}
bool key(MSG& m){
  if(m.message==WM_KEYUP&&m.wParam==VK_RETURN)armed=true;
  if(m.message!=WM_KEYDOWN && m.message!=WM_SYSKEYDOWN)return false;
  auto k=m.wParam;
  bool ctrl=GetKeyState(VK_CONTROL)<0,alt=GetKeyState(VK_MENU)<0;
  if(k>='1'&&k<='8'&&ctrl!=alt){act(Swatch+(int)(k-'1')+(alt?8:0));return true;}
  if(k==VK_ESCAPE){act(Cancel);return true;}
  if(k==VK_RETURN){if(armed && !(m.lParam&(1ll<<30)))act(OK);return true;}
  if(k==VK_TAB){auto next=GetFocus()==nameEdit?numEdit:nameEdit;SetFocus(next);SendMessageW(next,EM_SETSEL,0,-1);return true;}
  if(ctrl&&k=='A'){SendMessageW(GetFocus(),EM_SETSEL,0,-1);return true;}
  if(ctrl&&k=='S'){act(Save);return true;}
  return false;
}
} // namespace
int WINAPI wWinMain(HINSTANCE inst,HINSTANCE,LPWSTR,int){
  int n=0;auto argv=CommandLineToArgvW(GetCommandLineW(),&n);
  if(n!=3 || !pipe.open(argv[1]))return 1;
  host=(HWND)(UINT_PTR)_wcstoui64(argv[2],nullptr,10);LocalFree(argv);
  if(!IsWindow(host)||pipe.read(0,3)!="?--")return 2;
  std::istringstream init(pipe.read(16384,65536));
  string s;std::getline(init,s);if(s!="MarkerPad/3")return 3;
  std::getline(init,s);active=chosen=atoi(s.c_str())-1;
  if(chosen<0||chosen>=6)return 3;
  std::getline(init,s);markerId=atoi(s.c_str());
  std::getline(init,s);bool setup=s=="1";
  std::getline(init,s);start.parse(s);
  for(auto& slot:slots){std::getline(init,s);slot.parse(s);}
  if(markerId<0)start=slots[active];
  if(!start.used)start.rgb=0xffb940;
  stamp=wide(pipe.read(16,47).c_str());
  SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
  INITCOMMONCONTROLSEX common{sizeof(common),ICC_STANDARD_CLASSES};InitCommonControlsEx(&common);
  WNDCLASSW wc{};wc.hInstance=inst;wc.lpszClassName=L"MarkerPad.Native.v3";
  wc.lpfnWndProc=proc;wc.hCursor=LoadCursor(nullptr,IDC_ARROW);
  if(!RegisterClassW(&wc))return 4;
  POINT mouse;GetCursorPos(&mouse);
  MONITORINFO mon{sizeof(mon)};GetMonitorInfoW(MonitorFromPoint(mouse,MONITOR_DEFAULTTONEAREST),&mon);
  auto a=mon.rcWork;
  win=CreateWindowExW(WS_EX_TOOLWINDOW,wc.lpszClassName,markerId<0?L"新建标记 · MarkerPad":L"编辑标记 · MarkerPad",
      WS_POPUP|WS_CLIPCHILDREN,a.left+1,a.top+1,1,1,host,nullptr,inst,nullptr);
  if(!win)return 5;
  scale=GetDpiForWindow(win)/96.;
  SetWindowPos(win,nullptr,(a.left+a.right-px(W))/2,(a.top+a.bottom-px(H))/2,px(W),px(H),SWP_NOZORDER|SWP_NOACTIVATE);
  DWORD style=WS_VISIBLE|WS_CHILD|ES_AUTOHSCROLL|WS_TABSTOP;
  nameEdit=CreateWindowExW(0,L"EDIT",L"",style,0,0,1,1,win,(HMENU)10,inst,nullptr);
  numEdit=CreateWindowExW(0,L"EDIT",L"",style|ES_NUMBER,0,0,1,1,win,(HMENU)11,inst,nullptr);
  if(!nameEdit||!numEdit)return 6;
  layout();
  SendMessageW(nameEdit,EM_SETLIMITTEXT,1800,0);SendMessageW(numEdit,EM_SETLIMITTEXT,10,0);
  SendMessageW(nameEdit,EM_SETCUEBANNER,TRUE,(LPARAM)L"输入标记名称");
  SendMessageW(numEdit,EM_SETCUEBANNER,TRUE,(LPARAM)L"自动");
  if(markerId>=0)SetWindowTextW(numEdit,to_wstring(markerId).c_str());
  setDraft(start);
  if(setup)info(L"请先保存一组快捷预设");
  if(pipe.read(2,1)=="!")return 0;
  pipe.send(0,"R");
  ShowWindow(win,SW_SHOW);
  SetForegroundWindow(win);SetFocus(nameEdit);SendMessageW(nameEdit,EM_SETSEL,0,-1);
  if(markerId>=0)initialFocus=GetTickCount64()+100;
  UpdateWindow(win);SetTimer(win,1,24,nullptr);
  MSG m;
  while(GetMessageW(&m,nullptr,0,0)>0){if(!key(m)){TranslateMessage(&m);DispatchMessageW(&m);}}
  releaseCache();
  CloseHandle(pipe.file);pipe.file=INVALID_HANDLE_VALUE;
  for(int i=0;i<40;i++){
    if(DeleteFileW(pipe.path.c_str())||GetLastError()==ERROR_FILE_NOT_FOUND)break;
    Sleep(12);
  }
  return 0;
}
