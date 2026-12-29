unit uKnopf;
{$mode objfpc}{$H+}
// Flacher Knopf mit Hover, Markierung des aktiven Werkzeugs und Tastaturbedienung.
interface

uses
  Classes, Types, Controls, Graphics, LCLType;

type
  TKnopf = class(TCustomControl)
  private
    FMaus, FAktiv, FDunkel: Boolean;
    procedure SetzeAktiv(Wert: Boolean);
  protected
    procedure Paint; override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure EnabledChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    property Aktiv: Boolean read FAktiv write SetzeAktiv;
    property Dunkel: Boolean read FDunkel write FDunkel;
  end;

const
  // TColor ist $00BBGGRR.
  FarbeLeiste = TColor($00332922);   // Schiefer
  FarbeSchwebe = TColor($004A3D33);
  FarbeAkzent = TColor($00A86A1F);   // Blau
  FarbeKopf = TColor($00FAF8F7);

implementation

constructor TKnopf.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TabStop := True;
  Cursor := crHandPoint;
  AccessibleRole := larButton;
end;

procedure TKnopf.SetzeAktiv(Wert: Boolean);
begin
  if FAktiv = Wert then Exit;
  FAktiv := Wert;
  Invalidate;
end;

procedure TKnopf.Paint;
var
  R: TRect;
  Grund, Schrift: TColor;
  Stil: TTextStyle;
begin
  if FDunkel then
  begin
    Grund := FarbeLeiste;
    Schrift := TColor($00F0ECE8);
    if FMaus then Grund := FarbeSchwebe;
  end
  else
  begin
    Grund := FarbeKopf;
    Schrift := TColor($00332922);
    if FMaus and Enabled then Grund := TColor($00EDE7E3);
  end;
  Canvas.Brush.Color := Color;
  Canvas.FillRect(ClientRect);
  if FAktiv then
  begin
    Grund := FarbeAkzent;
    Schrift := clWhite;
  end;
  if not Enabled then Schrift := TColor($00BBB4AF);

  R := ClientRect;
  InflateRect(R, -Scale96ToForm(3), -Scale96ToForm(2));
  Canvas.Brush.Color := Grund;
  Canvas.Pen.Color := Grund;
  Canvas.RoundRect(R, Scale96ToForm(10), Scale96ToForm(10));
  if Focused then
  begin
    Canvas.Brush.Style := bsClear;
    Canvas.Pen.Color := Schrift;
    Canvas.RoundRect(R, Scale96ToForm(10), Scale96ToForm(10));
    Canvas.Brush.Style := bsSolid;
  end;

  Canvas.Font.Assign(Font);
  Canvas.Font.Color := Schrift;
  Stil := Canvas.TextStyle;
  Stil.Alignment := taCenter;
  Stil.Layout := tlCenter;
  Stil.Opaque := False;
  Stil.ShowPrefix := False;
  if FDunkel then
  begin
    Stil.Alignment := taLeftJustify;
    Inc(R.Left, Scale96ToForm(12));
  end;
  Canvas.TextRect(R, R.Left, R.Top, Caption, Stil);
end;

procedure TKnopf.MouseEnter;
begin
  inherited;
  FMaus := True;
  Invalidate;
end;

procedure TKnopf.MouseLeave;
begin
  inherited;
  FMaus := False;
  Invalidate;
end;

procedure TKnopf.DoEnter;
begin
  inherited;
  Invalidate;
end;

procedure TKnopf.DoExit;
begin
  inherited;
  Invalidate;
end;

procedure TKnopf.EnabledChanged;
begin
  inherited;
  Invalidate;
end;

procedure TKnopf.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;
  if (Key = VK_RETURN) or (Key = VK_SPACE) then
  begin
    Key := 0;
    Click;
  end;
end;

end.
