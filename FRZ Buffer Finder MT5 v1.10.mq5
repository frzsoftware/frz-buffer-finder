//+------------------------------------------------------------------+
//|                                            FRZ Buffer Finder     |
//|  Free tool: shows every buffer of any custom indicator, its      |
//|  values on recent bars and under the mouse, and which buffers    |
//|  look like signal/arrow buffers. Same source for MT4 and MT5.    |
//|                                                                  |
//|  v1.10  Redesigned panel: aligned table, the box always fits its |
//|         text, buffer type and last set bar in their own columns. |
//|  v1.00  First release.                                           |
//+------------------------------------------------------------------+
#property copyright   "FRZ Software Official"
#property link        "https://www.frzsoftware.com"
#property version     "1.10"
#property description "Copyright (c) 2026 FRZ Software. Licensed under the MIT License (see LICENSE).\n\nDisclaimer: This software is provided as is without any warranties. We are not responsible for any losses you may incur. Use it at your own risk.\n\n# User Manuals: frzsoftware.com/kb\n# Discord Forum: frzsoftware.com/discord\n# Technical Support Bot: frzsoftware.com/tech"
#ifndef __MQL5__
#property strict
#endif
#property indicator_chart_window
#property indicator_buffers 0
#ifdef __MQL5__
#property indicator_plots 0
#endif

//--- inputs
input string   h1 = "<<<<< Indicator to inspect >>>>>";            // <<<<< Indicator to inspect >>>>>
#ifdef __MQL5__
input string   IndicatorName = "Examples\\MACD";                  // 1. Indicator name (as in Navigator, with subfolder)
#else
input string   IndicatorName = "MACD";                            // 1. Indicator name (as in Navigator, with subfolder)
#endif
input int      MaxBuffers    = 16;                                // 2. Buffers to check (MT4; MT5 finds them itself)
input string   h2 = "<<<<< Display >>>>>";                        // <<<<< Display >>>>>
input int      BarsShown     = 5;                                 // 3. Recent bars shown (1-6)
input bool     FollowMouse   = true;                              // 4. Show values at the bar under the mouse
input int      ScanBars      = 500;                               // 5. Bars scanned to classify each buffer
input int      FontSize      = 9;                                 // 6. Font size
input color    TextColor     = clrBlack;                          // 7. Text colour
input color    SignalColor   = clrGreen;                          // 8. Colour for signal/arrow buffers
input color    PanelColor    = clrWhiteSmoke;                     // 9. Panel background
input int      XOffset       = 10;                                // 10. Panel X offset (pixels)
input int      YOffset       = 40;                                // 11. Panel Y offset (pixels)
input string   h3 = "<<<<< Export >>>>>";                         // <<<<< Export >>>>>
input bool     ExportCSV     = false;                             // 12. Save buffer values to a CSV file (MQL Files folder)

#define PFX "FRZBF_"
#define MAXB 64

int    nBuf = 0;
int    mouseShift = -1;
bool   loadFailed = false;
bool   exported = false;
string lastErr = "";
#ifdef __MQL5__
int    hInd = INVALID_HANDLE;
#endif
// cached scan results (refreshed on a new bar or every 15 s, not on every mouse move)
string cKind[MAXB];
int    cSet[MAXB], cLast[MAXB], cScan[MAXB];
int    cN = -2;
datetime lastScanBar = 0, lastScanTime = 0;

//+------------------------------------------------------------------+
int ClampI(int v,int lo,int hi){ return v<lo?lo:(v>hi?hi:v); }

bool IsEmptyVal(double v)
{
   return (v==EMPTY_VALUE || v>=DBL_MAX || v==2147483647.0 || v!=v);
}

// value of buffer b at bar shift s; returns false if it could not be read
bool ReadVal(int b,int s,double &v)
{
#ifdef __MQL5__
   double a[1];
   if(CopyBuffer(hInd,b,s,1,a)!=1) return false;
   v=a[0]; return true;
#else
   ResetLastError();
   v=iCustom(_Symbol,_Period,IndicatorName,b,s);
   int e=GetLastError();
   if(e==4072 || e==4802) { lastErr="error "+IntegerToString(e); return false; }
   return true;
#endif
}

//+------------------------------------------------------------------+
//| Panel drawing: every text is measured first, then the box and    |
//| the columns are sized to fit, so nothing can leave the panel.    |
//+------------------------------------------------------------------+
#define FONT_N "Segoe UI"
#define FONT_B "Segoe UI Semibold"
#define MAXC 10                          // Buf, Type, mouse, up to 6 bars, Last set
#define MAXNAME 34                       // longest indicator/object name shown

string gTxt[MAXB+1][MAXC];               // table cells, row 0 = column titles
color  gCol[MAXB+1][MAXC];
string gTip[MAXB+1];                     // tooltip of the Type cell
string gTop[4],  gBot[8];                // text lines above and below the table
color  gTopC[4], gBotC[8];
bool   gBotSmall[8];
int    nTop=0, nBot=0, nRow=0, nCol=0, nLab=0;

color Blend(color bg,color fg,double f)  // f = share of fg
{
   int r=(int)MathRound(( bg     &255)*(1-f)+( fg     &255)*f);
   int g=(int)MathRound(((bg>>8) &255)*(1-f)+((fg>>8) &255)*f);
   int b=(int)MathRound(((bg>>16)&255)*(1-f)+((fg>>16)&255)*f);
   return (color)(r|(g<<8)|(b<<16));
}

string Short(string t,int maxLen)
{
   if(StringLen(t)<=maxLen) return t;
   return StringSubstr(t,0,maxLen-1)+ShortToString(0x2026);
}

int SmallSize(){ return MathMax(FontSize-1,6); }

void Measure(string t,string font,int size,int &w,int &h)
{
   uint uw=0,uh=0;
   TextSetFont(font,-size*10);
   if(!TextGetSize(t,uw,uh) || uw==0){ uw=(uint)(StringLen(t)*size); uh=(uint)(size*2); }
   w=(int)uw; h=(int)uh;
}

// decimals shown for one buffer: price-like values use the symbol's digits,
// everything else about 4 significant digits; whole numbers get none
int RowDigits(double &v[],bool &ok[],int cnt)
{
   double mx=0; bool whole=true;
   for(int i=0;i<cnt;i++)
   {
      if(!ok[i] || IsEmptyVal(v[i])) continue;
      mx=MathMax(mx,MathAbs(v[i]));
      if(v[i]!=MathRound(v[i])) whole=false;
   }
   if(whole || mx<=0) return 0;
   double px=iClose(_Symbol,_Period,0);
   if(px>0 && mx>px*0.5 && mx<px*2.0) return _Digits;
   return ClampI(3-(int)MathFloor(MathLog(mx)/MathLog(10.0)),2,8);
}

string Fmt(double v,int digits)
{
   if(IsEmptyVal(v)) return "empty";
   if(MathAbs(v)>=1e10) return StringFormat("%.3e",v);
   return DoubleToString(v,digits);
}

void SetLabel(int x,int y,string text,string font,int size,color c,bool right,string tip)
{
   string n=PFX+"L"+IntegerToString(nLab++);
   if(ObjectFind(0,n)<0)
   {
      ObjectCreate(0,n,OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
   }
   ObjectSetInteger(0,n,OBJPROP_ANCHOR,right?ANCHOR_RIGHT_UPPER:ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetString(0,n,OBJPROP_TOOLTIP,tip==""?"\n":tip);
#ifdef __MQL5__
   ObjectSetString(0,n,OBJPROP_FONT,font);
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,size);
   ObjectSetInteger(0,n,OBJPROP_COLOR,c);
   ObjectSetString(0,n,OBJPROP_TEXT,text);
#else
   ObjectSetText(n,text,size,font,c);
#endif
}

void SetRect(string id,int x,int y,int w,int h,color bg,color border)
{
   string n=PFX+id;
   if(ObjectFind(0,n)<0)
   {
      ObjectCreate(0,n,OBJ_RECTANGLE_LABEL,0,0,0);
      ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
      ObjectSetInteger(0,n,OBJPROP_BORDER_TYPE,BORDER_FLAT);
      ObjectSetInteger(0,n,OBJPROP_WIDTH,1);
      ObjectSetString(0,n,OBJPROP_TOOLTIP,"\n");
   }
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,n,OBJPROP_XSIZE,w);
   ObjectSetInteger(0,n,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,n,OBJPROP_BGCOLOR,bg);
   ObjectSetInteger(0,n,OBJPROP_COLOR,border);
}

void AddTop(string t,color c){ if(nTop<4){ gTop[nTop]=t; gTopC[nTop]=c; nTop++; } }
void AddBot(string t,color c,bool small){ if(nBot<8){ gBot[nBot]=t; gBotC[nBot]=c; gBotSmall[nBot]=small; nBot++; } }
void Cell(int r,int c,string t,color k){ gTxt[r][c]=t; gCol[r][c]=k; }

// lay out and draw: title, separator, messages, table, separator, footer
void DrawPanel()
{
   int w=0,h=0,hT=0,hN=0,hS=0;
   int pad=FontSize+3, gap=FontSize*2, x0=XOffset+pad;
   color line=Blend(PanelColor,TextColor,0.28);
   string title="FRZ Buffer Finder - "+Short(IndicatorName,MAXNAME);

   // measure
   Measure("Ag",FONT_N,FontSize,w,hN);
   Measure("Ag",FONT_N,SmallSize(),w,hS);
   Measure(title,FONT_B,FontSize+1,w,hT);
   int inner=w;
   for(int i=0;i<nTop;i++){ Measure(gTop[i],FONT_N,FontSize,w,h); inner=MathMax(inner,w); }
   for(int i=0;i<nBot;i++){ Measure(gBot[i],FONT_N,gBotSmall[i]?SmallSize():FontSize,w,h); inner=MathMax(inner,w); }
   int cw[MAXC]; ArrayInitialize(cw,0);
   int table=0;
   for(int c=0;c<nCol;c++)
   {
      for(int r=0;r<nRow;r++){ Measure(gTxt[r][c],r==0?FONT_B:FONT_N,FontSize,w,h); cw[c]=MathMax(cw[c],w); }
      table+=cw[c]+(c>0?gap:0);
   }
   if(nCol>1 && table<inner){ gap+=(inner-table)/(nCol-1); table+=((inner-table)/(nCol-1))*(nCol-1); }
   inner=MathMax(inner,table)+2;

   // positions
   int rowH=hN+3, headH=hN+6;
   int W=inner+2*pad;
   int ySep1=YOffset+pad-2+hT+6;
   int y=ySep1+7;
   int yTop=y;   y+=nTop*rowH;
   int yTab=y;   if(nRow>0) y+=headH+3+(nRow-1)*rowH;
   int ySep2=y+4;
   if(nBot>0)
   {
      y=ySep2+7;
      for(int i=0;i<nBot;i++) y+=(gBotSmall[i]?hS+1:rowH);
   }
   int H=y+pad-3-YOffset;

   // objects created later cover older ones: when a box is new, the text is
   // created again after it, so it always stays in front
   if(ObjectFind(0,PFX+"BG")<0 || (nRow>0 && ObjectFind(0,PFX+"HEAD")<0)) ObjectsDeleteAll(0,PFX+"L");
   SetRect("BG",XOffset,YOffset,W,H,PanelColor,clrSilver);
   if(nRow>0) SetRect("HEAD",XOffset+1,yTab,W-2,headH,Blend(PanelColor,TextColor,0.07),Blend(PanelColor,TextColor,0.07));
   else       ObjectDelete(0,PFX+"HEAD");
   SetRect("SEP1",x0,ySep1,W-2*pad,1,line,line);
   if(nBot>0) SetRect("SEP2",x0,ySep2,W-2*pad,1,line,line);
   else       ObjectDelete(0,PFX+"SEP2");

   // text
   nLab=0;
   SetLabel(x0,YOffset+pad-2,title,FONT_B,FontSize+1,TextColor,false,IndicatorName);
   for(int i=0;i<nTop;i++) SetLabel(x0,yTop+i*rowH,gTop[i],FONT_N,FontSize,gTopC[i],false,"");
   for(int r=0;r<nRow;r++)
   {
      int x=x0, yr=(r==0?yTab+3:yTab+headH+3+(r-1)*rowH);
      for(int c=0;c<nCol;c++)
      {
         bool right=(c>1);               // Buf and Type to the left, numbers to the right
         SetLabel(right?x+cw[c]:x,yr,gTxt[r][c],r==0?FONT_B:FONT_N,FontSize,gCol[r][c],right,(c==1 && r>0)?gTip[r]:"");
         x+=cw[c]+gap;
      }
   }
   y=ySep2+7;
   for(int i=0;i<nBot;i++)
   {
      SetLabel(x0,y,gBot[i],FONT_N,gBotSmall[i]?SmallSize():FontSize,gBotC[i],false,"");
      y+=(gBotSmall[i]?hS+1:rowH);
   }
   // remove labels left over from a longer panel
   for(int i=nLab;ObjectFind(0,PFX+"L"+IntegerToString(i))>=0;i++) ObjectDelete(0,PFX+"L"+IntegerToString(i));
   ChartRedraw();
}

//+------------------------------------------------------------------+
int CountBuffers()
{
#ifdef __MQL5__
   if(hInd==INVALID_HANDLE) return 0;
   if(BarsCalculated(hInd)<=0) return -1;          // not ready yet
   double a[1]; int n=0;
   for(int b=0;b<MAXB;b++){ if(CopyBuffer(hInd,b,0,1,a)!=1) break; n++; }
   return n;
#else
   double v; int n=0;
   for(int b=0;b<ClampI(MaxBuffers,1,MAXB);b++){ if(!ReadVal(b,0,v)) return 0; n++; }
   return n;
#endif
}

// classify buffer b over the last ScanBars closed and open bars
string Classify(int b,int &setCount,int &lastSet,int &scanned)
{
   int bars=ClampI(ScanBars,10,5000);
   int avail=Bars(_Symbol,_Period);
   if(bars>avail) bars=avail;
   setCount=0; lastSet=-1; scanned=bars;
#ifdef __MQL5__
   double a[];
   ArraySetAsSeries(a,true);
   int got=CopyBuffer(hInd,b,0,bars,a);
   if(got<=0) return "no data";
   scanned=got;
   for(int s=0;s<got;s++){ double v=a[s]; if(!IsEmptyVal(v) && v!=0.0){ setCount++; if(lastSet<0) lastSet=s; } }
#else
   for(int s=0;s<bars;s++){ double v=iCustom(_Symbol,_Period,IndicatorName,b,s); if(!IsEmptyVal(v) && v!=0.0){ setCount++; if(lastSet<0) lastSet=s; } }
#endif
   if(setCount==0) return "always empty/0";
   double pct=100.0*setCount/scanned;
   if(pct>=90) return "line/value";
   if(pct<=30) return "SIGNAL/ARROW";
   return "partial line";
}

int CountArrowObjects(string &lastName)
{
   int total=ObjectsTotal(0,-1,-1), n=0; datetime best=0; lastName="";
   for(int i=0;i<total;i++)
   {
      string nm=ObjectName(0,i,-1,-1);
      if(StringFind(nm,PFX)==0) continue;
      long t=ObjectGetInteger(0,nm,OBJPROP_TYPE);
      if(t==OBJ_ARROW || t==OBJ_ARROW_UP || t==OBJ_ARROW_DOWN || t==OBJ_ARROW_BUY || t==OBJ_ARROW_SELL
         || t==OBJ_ARROW_CHECK || t==OBJ_ARROW_STOP || t==OBJ_ARROW_THUMB_UP || t==OBJ_ARROW_THUMB_DOWN)
      {
         n++;
         datetime tm=(datetime)ObjectGetInteger(0,nm,OBJPROP_TIME,0);
         if(tm>=best){ best=tm; lastName=nm; }
      }
   }
   return n;
}

void ExportFile()
{
   if(exported || nBuf<=0) return;
   string nm=IndicatorName; StringReplace(nm,"\\","_"); StringReplace(nm,"/","_");
   string file="FRZ Buffer Finder "+nm+" "+_Symbol+" "+IntegerToString(PeriodSeconds()/60)+"m.csv";
   int f=FileOpen(file,FILE_WRITE|FILE_CSV|FILE_ANSI,',');
   if(f==INVALID_HANDLE){ Print("FRZ Buffer Finder: cannot write ",file); return; }
   string head="time";
   for(int b=0;b<nBuf;b++) head+=",buffer "+IntegerToString(b);
   FileWriteString(f,head+"\r\n");
   int bars=MathMin(ClampI(ScanBars,10,5000),Bars(_Symbol,_Period));
   for(int s=bars-1;s>=0;s--)
   {
      string line=TimeToString(iTime(_Symbol,_Period,s),TIME_DATE|TIME_MINUTES);
      for(int b=0;b<nBuf;b++){ double v; if(ReadVal(b,s,v) && !IsEmptyVal(v)) line+=","+DoubleToString(v,8); else line+=","; }
      FileWriteString(f,line+"\r\n");
   }
   FileClose(f);
   exported=true;
   Print("FRZ Buffer Finder: saved ",file," in the MQL Files folder");
}

//+------------------------------------------------------------------+
void Scan(bool force)
{
   datetime b0=iTime(_Symbol,_Period,0);
   if(!force && cN>=0 && b0==lastScanBar && TimeLocal()-lastScanTime<15) return;
   if(loadFailed) return;
   int n=CountBuffers();
   cN=n;
   if(n<0) return;
   for(int b=0;b<n;b++) cKind[b]=Classify(b,cSet[b],cLast[b],cScan[b]);
   lastScanBar=b0; lastScanTime=TimeLocal();
}

string KindName(string kind)
{
   if(kind=="line/value")   return "Line";
   if(kind=="SIGNAL/ARROW") return "Signal/Arrow";
   if(kind=="partial line") return "Partial";
   if(kind=="no data")      return "No data";
   return "Empty";
}

void Redraw()
{
   int cols=ClampI(BarsShown,1,6);
   if(FollowMouse && cols>5) cols=5;
   color soft=Blend(PanelColor,TextColor,0.58);
   nTop=0; nBot=0; nRow=0; nCol=0;

   if(loadFailed)
   {
      AddTop("Could not load this indicator ("+lastErr+").",clrRed);
      AddTop("Check the name: same as in Navigator,",TextColor);
      AddTop("with its subfolder, e.g. MyFolder\\MyIndicator",TextColor);
      DrawPanel(); return;
   }
   int n=cN;
   if(n<0){ AddTop("Loading the indicator...",TextColor); DrawPanel(); return; }
   nBuf=n;

   if(n==0)
   {
      AddTop("No buffers found. It may draw objects only",clrRed);
      AddTop("(see the object count below).",TextColor);
   }
   else
   {
      int first=(FollowMouse?3:2);       // column of bar 0
      int shown=n;
#ifndef __MQL5__
      // MT4 cannot tell how many buffers exist, so unused numbers at the end share one row
      while(shown>0 && cKind[shown-1]=="always empty/0") shown--;
      if(n-shown<3) shown=n;
#endif
      nRow=shown+1; nCol=first+cols+1;
      Cell(0,0,"Buf",TextColor);
      Cell(0,1,"Type",TextColor);
      if(FollowMouse) Cell(0,2,mouseShift>=0?"@"+IntegerToString(mouseShift):"Mouse",TextColor);
      for(int s=0;s<cols;s++) Cell(0,first+s,"Bar "+IntegerToString(s),TextColor);
      Cell(0,nCol-1,"Last set",TextColor);

      for(int b=0;b<shown;b++)
      {
         int r=b+1;
         color c=(cKind[b]=="SIGNAL/ARROW"?SignalColor:TextColor);
         double v[7]; bool ok[7];        // bars 0..cols-1, then the bar under the mouse
         for(int s=0;s<7;s++){ v[s]=0; ok[s]=false; }
         for(int s=0;s<cols;s++) ok[s]=ReadVal(b,s,v[s]);
         if(FollowMouse && mouseShift>=0) ok[6]=ReadVal(b,mouseShift,v[6]);
         int dg=RowDigits(v,ok,7);

         Cell(r,0,IntegerToString(b),c);
         Cell(r,1,KindName(cKind[b]),c);
         gTip[r]="Set on "+IntegerToString(cSet[b])+" of the last "+IntegerToString(cScan[b])+" bars";
         if(FollowMouse) Cell(r,2,ok[6]?Fmt(v[6],dg):"-",(ok[6] && !IsEmptyVal(v[6]))?c:soft);
         for(int s=0;s<cols;s++) Cell(r,first+s,ok[s]?Fmt(v[s],dg):"?",(ok[s] && !IsEmptyVal(v[s]))?c:soft);
         Cell(r,nCol-1,cLast[b]>=0?"bar "+IntegerToString(cLast[b]):"-",cLast[b]>=0?c:soft);
      }
      if(shown<n)
      {
         Cell(nRow,0,IntegerToString(shown)+"-"+IntegerToString(n-1),soft);
         Cell(nRow,1,"Empty",soft);
         for(int k=2;k<nCol;k++) Cell(nRow,k,"-",soft);
         gTip[nRow]="Not used by this indicator, or not set on the last "+IntegerToString(cScan[shown])+" bars";
         nRow++;
      }
   }
   string lastObj;
   int arrows=CountArrowObjects(lastObj);
   AddBot("Arrow objects on chart: "+IntegerToString(arrows),TextColor,false);
   if(arrows>0) AddBot("Newest: "+Short(lastObj,MAXNAME),TextColor,false);
   AddBot("Bar 0 = open candle, bar 1 = last closed.",soft,true);
   AddBot("Empty and 0 are not counted as set.",soft,true);
   AddBot("Next: automate it with FRZ Indicator Automater",soft,true);
   DrawPanel();
   if(ExportCSV) ExportFile();
}

//+------------------------------------------------------------------+
int OnInit()
{
   IndicatorSetString(INDICATOR_SHORTNAME,"FRZ Buffer Finder");
   loadFailed=false; lastErr="";
#ifdef __MQL5__
   ResetLastError();
   hInd=iCustom(_Symbol,_Period,IndicatorName);
   if(hInd==INVALID_HANDLE){ loadFailed=true; lastErr="error "+IntegerToString(GetLastError()); }
#else
   double v;
   if(!ReadVal(0,0,v)) loadFailed=true;
#endif
   if(FollowMouse) ChartSetInteger(0,CHART_EVENT_MOUSE_MOVE,true);
   EventSetTimer(1);
   Scan(true);
   Redraw();
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0,PFX);
#ifdef __MQL5__
   if(hInd!=INVALID_HANDLE) IndicatorRelease(hInd);
#endif
   ChartRedraw();
}

void OnTimer(){ Scan(false); Redraw(); }

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
{
   if(!FollowMouse || id!=CHARTEVENT_MOUSE_MOVE) return;
   datetime t; double p; int sub;
   if(!ChartXYToTimePrice(0,(int)lparam,(int)dparam,sub,t,p) || sub!=0) return;
   int s=iBarShift(_Symbol,_Period,t,false);
   if(s!=mouseShift){ mouseShift=s; Redraw(); }
}

int OnCalculate(const int rates_total,const int prev_calculated,const datetime &time[],
                const double &open[],const double &high[],const double &low[],const double &close[],
                const long &tick_volume[],const long &volume[],const int &spread[])
{
   // timers don't run everywhere (e.g. Strategy Tester), so also refresh on the first
   // calculation, while the inspected indicator is still loading, and on each new bar
   if(prev_calculated==0 || cN<0 || iTime(_Symbol,_Period,0)!=lastScanBar)
   {
      Scan(true);
      Redraw();
   }
   return(rates_total);
}
//+------------------------------------------------------------------+
