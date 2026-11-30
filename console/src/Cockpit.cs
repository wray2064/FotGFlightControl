using System;
using System.Drawing;
using System.Windows.Forms;
partial class ControllerSetup {
 GamepadView padView=new GamepadView(); Label status=new Label(),selected=new Label();
 TableLayoutPanel cockpitShell,flightBody;
 Panel cockpitViewport;
 Control flightVisual,flightTune;
 bool embeddedCockpit;
 bool stackedFlight;
 bool fittingCockpit;
 TableLayoutPanel macroCards;
 Control[] macroCardControls=new Control[4];
 TableLayoutPanel nativeFooter;
 Control nativeFooterLabel,nativeRestore,nativeApply;
 bool compactNativeFooter;
 CheckBox advancedMode=new CheckBox();
 Control profilePage, buttonsPage, cockpitSetup;
 Button profileTab, buttonsTab, hotasTab;
 void FitCockpit(){if(cockpitViewport==null||cockpitShell==null||fittingCockpit)return;fittingCockpit=true;try{float scale=DeviceScale();int width=embeddedCockpit?cockpitViewport.ClientSize.Width:Math.Max(cockpitViewport.ClientSize.Width,1020);bool compact=embeddedCockpit&&width<1000;int macroColumns=width<(int)(900*scale)?1:2;ReflowFlightBody(compact);ReflowMacroCards(macroColumns);ReflowMacroSettings(compact,scale);ReflowMacroFooter(compact,scale);ReflowNativeFooter(compact,scale);if(macroHeading!=null)macroHeading.Text=compact?"04 / COMMAND WHEEL  ·  MACROS + MISSION":"04 / COMMAND WHEEL  ·  MACROS ON CARDINALS / MISSION ON DIAGONALS";int nominal=compact?(macroPage!=null&&macroPage.Visible?(macroColumns==1?1780:1420):1420):(macroPage!=null&&macroPage.Visible?1080:860);if(hotasPage!=null&&hotasPage.Visible)nominal=compact?(hotasShowSetup?1250:1080):(hotasShowSetup?900:700);cockpitShell.Size=new Size(width,Math.Max(cockpitViewport.ClientSize.Height,(int)Math.Ceiling(nominal*scale)));cockpitViewport.AutoScrollMinSize=new Size(0,cockpitShell.Height);cockpitViewport.PerformLayout();}finally{fittingCockpit=false;}}
 void ReflowFlightBody(bool stack){if(flightBody==null||stackedFlight==stack)return;stackedFlight=stack;flightBody.SuspendLayout();flightBody.Controls.Remove(flightVisual);flightBody.Controls.Remove(flightTune);flightBody.ColumnStyles.Clear();flightBody.RowStyles.Clear();flightBody.ColumnCount=stack?1:2;flightBody.RowCount=stack?2:1;if(stack){flightBody.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100));flightBody.RowStyles.Add(new RowStyle(SizeType.Percent,55));flightBody.RowStyles.Add(new RowStyle(SizeType.Percent,45));flightVisual.Margin=new Padding(0,0,0,12);flightTune.Margin=Padding.Empty;flightBody.Controls.Add(flightVisual,0,0);flightBody.Controls.Add(flightTune,0,1);}else{flightBody.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,62));flightBody.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,38));flightVisual.Margin=new Padding(0,0,14,0);flightTune.Margin=Padding.Empty;flightBody.Controls.Add(flightVisual,0,0);flightBody.Controls.Add(flightTune,1,0);}flightBody.ResumeLayout(true);}
 void ReflowMacroCards(int columns){if(macroCards==null||macroCards.ColumnCount==columns)return;macroCards.SuspendLayout();macroCards.Controls.Clear();macroCards.ColumnStyles.Clear();macroCards.RowStyles.Clear();macroCards.ColumnCount=columns;macroCards.RowCount=4/columns;for(int i=0;i<macroCards.ColumnCount;i++)macroCards.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100f/macroCards.ColumnCount));for(int i=0;i<macroCards.RowCount;i++)macroCards.RowStyles.Add(new RowStyle(SizeType.Percent,100f/macroCards.RowCount));for(int i=0;i<4;i++)macroCards.Controls.Add(macroCardControls[i],i%columns,i/columns);macroCards.ResumeLayout(true);}
 void ReflowNativeFooter(bool compact,float scale){if(nativeFooter==null||compactNativeFooter==compact)return;compactNativeFooter=compact;nativeFooter.SuspendLayout();nativeFooter.Controls.Clear();nativeFooter.ColumnStyles.Clear();nativeFooter.RowStyles.Clear();nativeFooter.ColumnCount=compact?2:3;nativeFooter.RowCount=compact?2:1;if(compact){nativeFooter.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,50));nativeFooter.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,50));nativeFooter.RowStyles.Add(new RowStyle(SizeType.Percent,35));nativeFooter.RowStyles.Add(new RowStyle(SizeType.Percent,65));nativeFooter.Controls.Add(nativeFooterLabel,0,0);nativeFooter.SetColumnSpan(nativeFooterLabel,2);nativeFooter.Controls.Add(nativeRestore,0,1);nativeFooter.Controls.Add(nativeApply,1,1);}else{nativeFooter.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100));nativeFooter.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute,200));nativeFooter.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute,200));nativeFooter.Controls.Add(nativeFooterLabel,0,0);nativeFooter.Controls.Add(nativeRestore,1,0);nativeFooter.Controls.Add(nativeApply,2,0);}cockpitShell.RowStyles[4]=new RowStyle(SizeType.Absolute,(int)Math.Ceiling((compact?124:72)*scale));nativeFooter.ResumeLayout(true);}
 static readonly Color Night=Color.Black,Surface=Color.FromArgb(8,10,7),Ink=Color.FromArgb(247,220,82),Cyan=Color.FromArgb(249,223,54);
 void BuildCockpit(){
 SuspendLayout();FormBorderStyle=FormBorderStyle.None;MaximizedBounds=Screen.FromControl(this).WorkingArea;Icon=new Icon(ConsoleAsset.File(System.IO.Path.Combine("Assets","FlightControl.ico")));Text="FotG | Hangar Bay Console";Font=new Font("Segoe UI",10);AutoScaleDimensions=new SizeF(96,96);AutoScaleMode=AutoScaleMode.Dpi;BackColor=Night;ForeColor=Ink;ClientSize=new Size(1140,900);MinimumSize=new Size(640,440);StartPosition=FormStartPosition.CenterScreen;DoubleBuffered=true;
 var viewport=new Panel{Dock=DockStyle.Fill,AutoScroll=true,BackColor=Night};cockpitViewport=viewport;Controls.Add(viewport);
 var shell=Grid(1,5);shell.Dock=DockStyle.None;shell.Padding=new Padding(22);shell.BackColor=Night;Rows(shell,86,170,54,-1,72);viewport.Controls.Add(shell);
 cockpitShell=shell;
 viewport.Resize+=delegate{FitCockpit();};FitCockpit();
 var head=Grid(2,2);head.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,72));head.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,28));Rows(head,48,38);
 var brand=new TargetingTitle{Dock=DockStyle.Fill};head.Controls.Add(brand,0,0);head.SetRowSpan(brand,2);
 head.MouseDown+=DragHeader;brand.MouseDown+=DragHeader;brand.DoubleClick+=delegate{ToggleMaximize();};
 var chrome=Grid(5,1);for(int i=0;i<5;i++)chrome.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,20));chrome.Controls.Add(WindowButton("i","About",delegate{OpenAbout();}),0,0);chrome.Controls.Add(WindowButton("?","Help",delegate{OpenHelp();}),1,0);chrome.Controls.Add(WindowButton("−","Minimize",delegate{WindowState=FormWindowState.Minimized;}),2,0);chrome.Controls.Add(WindowButton("□","Maximize or restore",delegate{ToggleMaximize();}),3,0);chrome.Controls.Add(WindowButton("×","Close",delegate{Close();}),4,0);head.Controls.Add(chrome,1,0);status=LabelText("SEARCHING FOR CONTROLLER",8,Color.FromArgb(105,224,91));status.TextAlign=ContentAlignment.MiddleRight;head.Controls.Add(status,1,1);shell.Controls.Add(head,0,0);
 var setup=Grid(3,4);setup.BackColor=Surface;TargetingFrame.Apply(setup);setup.Padding=new Padding(12);setup.Margin=new Padding(0,0,0,14);setup.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,55));setup.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,25));setup.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,20));Rows(setup,26,42,26,42);
 setup.Controls.Add(LabelText("01 / GAME INSTALLATION",9,Cyan),0,0);root.Dock=DockStyle.Fill;root.Font=new Font("Segoe UI",12);root.BackColor=Night;root.ForeColor=Ink;root.Leave+=delegate{LoadPilots();RefreshWheelModFolder();};root.KeyDown+=delegate(object sender,KeyEventArgs e){if(e.KeyCode==Keys.Enter){LoadPilots();RefreshWheelModFolder();e.SuppressKeyPress=true;}};setup.Controls.Add(root,0,1);setup.SetColumnSpan(root,2);setup.Controls.Add(ActionButton("Browse folder",delegate{using(var d=new FolderBrowserDialog()){if(d.ShowDialog()==DialogResult.OK){root.Text=d.SelectedPath;LoadPilots();RefreshWheelModFolder();}}}),2,1);
 setup.Controls.Add(LabelText("ACTIVE PILOT",9,Ink),0,2);setup.Controls.Add(LabelText("FLIGHT GAMEPAD SLOT",9,Ink),1,2);pilots.Font=new Font("Segoe UI",12);pilots.BackColor=Night;pilots.ForeColor=Ink;pilots.FlatStyle=FlatStyle.Flat;pilots.Dock=DockStyle.Fill;pilots.DropDownStyle=ComboBoxStyle.DropDownList;setup.Controls.Add(pilots,0,3);pilots.SelectedIndexChanged+=delegate{LoadPilot();};slot.Font=new Font("Segoe UI",12);slot.BackColor=Night;slot.ForeColor=Ink;slot.FlatStyle=FlatStyle.Flat;slot.Dock=DockStyle.Fill;slot.DropDownStyle=ComboBoxStyle.DropDownList;slot.Items.AddRange(new object[]{0,1,2,3});slot.SelectedIndex=0;setup.Controls.Add(slot,1,3);setup.Controls.Add(ActionButton("Reload pilots",delegate{LoadPilots();}),2,3);cockpitSetup=setup;shell.Controls.Add(setup,0,1);
 var tabs=Grid(6,1);tabRow=tabs;for(int i=0;i<6;i++)tabs.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,i<5?15f:25f));tabs.RowStyles.Add(new RowStyle(SizeType.Percent,100));
 flightTabButton=ActionButton("Flight response",delegate{ShowPage(false);});
 deckTabButton=ActionButton("Wheels",delegate{ShowPage(true);});
 buttonsTab=ActionButton("Buttons",delegate{ShowPage(false,false,true);});
 profileTab=ActionButton("Profiles",delegate{ShowPage(false,true);});
 advancedMode.Appearance=Appearance.Button;advancedMode.Dock=DockStyle.Fill;advancedMode.TextAlign=ContentAlignment.MiddleCenter;
 advancedMode.CheckedChanged+=delegate{UpdateMode();};
 tabs.Controls.Add(flightTabButton,0,0);tabs.Controls.Add(deckTabButton,1,0);tabs.Controls.Add(buttonsTab,2,0);tabs.Controls.Add(profileTab,3,0);hotasTab=ActionButton("HOTAS",delegate{ShowPage(false,false,false,true);});tabs.Controls.Add(hotasTab,4,0);tabs.Controls.Add(BuildModeSwitch(),5,0);shell.Controls.Add(tabs,0,2);
 contentHost=new Panel{Dock=DockStyle.Fill};shell.Controls.Add(contentHost,0,3);
 flightPage=Grid(2,1);var body=flightPage;flightBody=body;body.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,62));body.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,38));contentHost.Controls.Add(body);
 var visual=Grid(1,4);flightVisual=visual;visual.BackColor=Surface;TargetingFrame.Apply(visual);visual.Padding=new Padding(14);visual.Margin=new Padding(0,0,14,0);Rows(visual,30,-1,70,52);visual.Controls.Add(LabelText("02 / CONTROLLER TELEMETRY",10,Cyan),0,0);padView.Dock=DockStyle.Fill;visual.Controls.Add(padView,0,1);selected=LabelText("SELECT A CONTROL\nClick a control or press a button to identify it.",10,Ink);visual.Controls.Add(selected,0,2);padView.Selected+=delegate(string name){selected.Text=name+"\n"+GamepadView.Description(name);};visual.Controls.Add(LabelText("Green: pressed   /   Red: selected\nSticks and triggers show live travel",9,Color.FromArgb(179,157,77)),0,3);body.Controls.Add(visual,0,0);
 var tune=Grid(1,10);flightTune=tune;tune.BackColor=Surface;TargetingFrame.Apply(tune);tune.Padding=new Padding(14);Rows(tune,30,26,44,26,44,40,48,50,52,-1);tune.Controls.Add(LabelText("03 / RESPONSE TUNING",10,Cyan),0,0);tune.Controls.Add(LabelText("Sensitivity / 0 - 9",10,Ink),0,1);sensitivity.BackColor=Night;sensitivity.ForeColor=Ink;sensitivity.Maximum=9;sensitivity.Dock=DockStyle.Fill;tune.Controls.Add(sensitivity,0,2);tune.Controls.Add(LabelText("Center deadzone / 0 - 45%",10,Ink),0,3);deadzone.BackColor=Night;deadzone.ForeColor=Ink;deadzone.Maximum=45;deadzone.Dock=DockStyle.Fill;tune.Controls.Add(deadzone,0,4);deadzone.ValueChanged+=delegate{padView.Deadzone=(float)deadzone.Value/100;padView.Invalidate();};useMouse.Font=new Font("Segoe UI",11);useMouse.Text="Use mouse to fly";useMouse.Dock=DockStyle.Fill;tune.Controls.Add(useMouse,0,5);
 var sample=Grid(2,1);sample.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,50));sample.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,50));sample.Controls.Add(ActionButton("Sample center",delegate{drift=0;calibrating=true;}),0,0);sample.Controls.Add(ActionButton("Finish sample",delegate{if(!calibrating)throw new Exception("Start a center sample first.");calibrating=false;deadzone.Value=Math.Min(45,(decimal)Math.Ceiling(drift*100+3));}),1,0);tune.Controls.Add(sample,0,6);
 live.Dock=DockStyle.Fill;live.Multiline=true;live.ReadOnly=true;live.BorderStyle=BorderStyle.None;live.BackColor=Surface;live.ForeColor=Color.FromArgb(105,224,91);live.Font=new Font("Consolas",9);tune.Controls.Add(live,0,7);tune.Controls.Add(LabelText("Release both sticks during sampling.\nClose the game before applying settings.",9,Ink),0,8);tune.Controls.Add(LabelText("NATIVE RESPONSE SETTINGS\nWheel macros are on the other tab.",9,Color.FromArgb(239,101,66)),0,9);body.Controls.Add(tune,1,0);
 macroPage=BuildMacroDeck();contentHost.Controls.Add(macroPage);
 var profiles=Grid(1,4);profiles.Padding=new Padding(18);profiles.BackColor=Surface;Rows(profiles,38,72,52,-1);
 profiles.Controls.Add(LabelText("Control profiles",12,Cyan),0,0);
 profiles.Controls.Add(LabelText("Back up wheel layouts, macros, button actions, axes and flight response. Select the pilot before importing.",10,Ink),0,1);
 var profileActions=Grid(2,1);profileActions.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,50));profileActions.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,50));
 profileActions.Controls.Add(ActionButton("Import profile",delegate{ImportProfile();}),0,0);
 profileActions.Controls.Add(ActionButton("Export profile",delegate{ExportProfile(layoutOrders);}),1,0);
 profiles.Controls.Add(profileActions,0,2);profilePage=profiles;contentHost.Controls.Add(profilePage);
 buttonsPage=BuildButtonEditor();contentHost.Controls.Add(buttonsPage);contentHost.Controls.Add(BuildHotasPage());UpdateMode();ShowPage(false);FormClosed+=delegate{CloseHotas();};
 var footer=Grid(3,1);nativeFooter=footer;footer.Padding=new Padding(0,14,0,0);footer.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100));footer.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute,200));footer.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute,200));nativeFooterLabel=LabelText("SELECT SLOT, THEN APPLY / BACKUP",9,Ink);footer.Controls.Add(nativeFooterLabel,0,0);nativeRestore=ActionButton("Restore latest backup",delegate{Restore();});footer.Controls.Add(nativeRestore,1,0);var apply=ActionButton("APPLY WITH BACKUP",delegate{Apply();});apply.BackColor=Color.FromArgb(110,88,8);apply.FlatAppearance.BorderColor=Color.FromArgb(255,236,120);apply.Font=new Font("Consolas",11,FontStyle.Bold);nativeApply=apply;footer.Controls.Add(apply,2,0);shell.Controls.Add(footer,0,4);
 root.Text=StartGame??FindGame();LoadPilots();RefreshWheelModFolder();FitCockpit();timer.Interval=33;timer.Tick+=delegate{Poll();};timer.Start();FormClosed+=delegate{timer.Dispose();};Shown+=delegate{var area=Screen.FromControl(this).WorkingArea;if(Width>area.Width||Height>area.Height){Size=new Size(Math.Min(Width,area.Width),Math.Min(Height,area.Height));Location=new Point(area.Left+(area.Width-Width)/2,area.Top+(area.Height-Height)/2);}};ResumeLayout(true);
 }
 // "CONTROLS" with a plain two-way switch, so the advanced view is easy to find. advancedMode still holds the state.
 Button modeSimple,modeAdvanced;
 Control BuildModeSwitch(){
  var box=Grid(1,2);Rows(box,18,-1);box.Margin=new Padding(6,0,0,0);
  var title=LabelText("CONTROLS",9,Cyan);title.TextAlign=ContentAlignment.BottomLeft;
  box.Controls.Add(title,0,0);
  var pair=Grid(2,1);pair.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,50));pair.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,50));pair.RowStyles.Add(new RowStyle(SizeType.Percent,100));
  modeSimple=ActionButton("Simple",delegate{advancedMode.Checked=false;});
  modeAdvanced=ActionButton("Advanced",delegate{advancedMode.Checked=true;});
  foreach(var b in new[]{modeSimple,modeAdvanced}){b.Margin=new Padding(1,2,1,0);b.Font=new Font("Consolas",9.5f,FontStyle.Bold);}
  modeSimple.AccessibleName="Controls: Simple";modeAdvanced.AccessibleName="Controls: Advanced";
  pair.Controls.Add(modeSimple,0,0);pair.Controls.Add(modeAdvanced,1,0);
  box.Controls.Add(pair,0,1);
  var tip=new ToolTip{AutoPopDelay=9000};
  tip.SetToolTip(modeSimple,"Simple: the recommended, tested settings.");
  tip.SetToolTip(modeAdvanced,"Advanced (experimental): button actions, custom flight axes, wheel macros and gestures.");
  advancedMode.CheckedChanged+=delegate{ShowModeSwitch();};
  ShowModeSwitch();
  return box;
 }
 void ShowModeSwitch(){
  if(modeSimple==null||modeAdvanced==null)return;
  TabLook(modeSimple,!advancedMode.Checked);TabLook(modeAdvanced,advancedMode.Checked);
 }
 // The HOTAS tab exists only when the experimental option is on (a tick box in Setup).
 TableLayoutPanel tabRow;
 void RefreshHotasAvailability(){
  if(hotasTab==null||tabRow==null)return;
  bool on=!String.IsNullOrEmpty(prefs)&&HotasOption.Enabled(System.IO.Path.Combine(prefs,"data"));
  if(!on&&hotasPage!=null&&hotasPage.Visible)ShowPage(false);
  hotasTab.Visible=on;
  for(int i=0;i<6;i++)tabRow.ColumnStyles[i].Width=i==5?25f:on?15f:i==4?0f:18.75f;
 }
 public void FocusControllerSlot(){ShowPage(false);slot.Focus();}
 static TableLayoutPanel Grid(int cols,int rows){return new TableLayoutPanel{Dock=DockStyle.Fill,ColumnCount=cols,RowCount=rows,Margin=Padding.Empty};}
 static void Rows(TableLayoutPanel p,params int[] heights){foreach(int h in heights)p.RowStyles.Add(h<0?new RowStyle(SizeType.Percent,100):new RowStyle(SizeType.Absolute,h));}
 static Label LabelText(string text,float size,Color color){return new Label{Text=text,Font=new Font("Consolas",Math.Max(size,10f)),ForeColor=color,Dock=DockStyle.Fill,TextAlign=ContentAlignment.MiddleLeft,AutoEllipsis=true,Margin=Padding.Empty};}
 Button ActionButton(string text,Action action){var b=new Button{Text=text,Dock=DockStyle.Fill,FlatStyle=FlatStyle.Flat,BackColor=Color.FromArgb(19,17,4),ForeColor=Ink,Font=new Font("Consolas",10.5f,FontStyle.Bold),Margin=new Padding(3),Cursor=Cursors.Hand,UseVisualStyleBackColor=false,AccessibleName=text};b.FlatAppearance.BorderColor=Color.FromArgb(185,158,37);b.FlatAppearance.BorderSize=1;b.FlatAppearance.MouseOverBackColor=Color.FromArgb(70,58,8);b.FlatAppearance.MouseDownBackColor=Color.FromArgb(110,90,10);
  b.MouseEnter+=delegate{if(b.Enabled)b.FlatAppearance.BorderColor=Color.FromArgb(255,243,150);};b.MouseLeave+=delegate{b.FlatAppearance.BorderColor=b.Focused?Color.White:Color.FromArgb(185,158,37);};
  b.GotFocus+=delegate{b.FlatAppearance.BorderColor=Color.White;b.Invalidate();};b.LostFocus+=delegate{b.FlatAppearance.BorderColor=Color.FromArgb(185,158,37);b.Invalidate();};
  b.EnabledChanged+=delegate{b.ForeColor=b.Enabled?Ink:Color.FromArgb(112,100,52);};
  b.Paint+=delegate(object sender,PaintEventArgs e){var g=e.Graphics;if(b.Enabled){using(var tick=new Pen(Color.FromArgb(255,226,70),2)){g.DrawLine(tick,1,1,10,1);g.DrawLine(tick,1,1,1,10);g.DrawLine(tick,b.Width-2,b.Height-2,b.Width-11,b.Height-2);g.DrawLine(tick,b.Width-2,b.Height-2,b.Width-2,b.Height-11);}}if(b.Focused&&b.Width>12&&b.Height>12){using(var f=new Pen(Color.White,1){DashStyle=System.Drawing.Drawing2D.DashStyle.Dash})g.DrawRectangle(f,4,4,b.Width-9,b.Height-9);}};
  b.Click+=delegate{try{action();}catch(Exception e){try{System.IO.File.AppendAllText(System.IO.Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"console-error.log"),DateTime.Now+" ["+b.Text+"] "+e+Environment.NewLine+Environment.NewLine);}catch(Exception){}MessageBox.Show(e.Message,Text);}};return b;}
}


