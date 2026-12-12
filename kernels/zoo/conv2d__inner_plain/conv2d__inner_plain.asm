{% set w = in0_d3 %}
{% set ow = out0_d3 %}
{% set wide = stride == 1 or w > 128 %}
{% set single = wide %}
{% set ns = stride == 2 %}
{% set np = 128 if ns else 32 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.full ~ '.H' %}
{% set chunks = ((ow-1)*stride+128)//128 if wide else 1 %}
{% set sample = stride if wide else 1 %}
{% set span = 128 // sample %}
{% set packed_rows = (4*ow+127)//128 %}

{# Buffer at most one four-row tile. Keep the residual so the final packed
   row uses its own scale, not the scale of the source image row. #}
{% macro stage(c) %}
 SET LR4 LR3 ; SET LR5 CR0 ; SET LR7 CR0 ;;
 {% if padding %}INC LR4 {{padding}} ;;{% endif %}
 INC.MODP2 LR5 LR4 {{2 if stride == 1 else 3}} ;;
 {% for i in range(4,-1,-1) %}
 {% if (2*chunks//stride)//(2**i) %}
 {% if (2*chunks//stride)//(2**i) > 1 %}ADD LR7 LR7 LR7 ;;{% endif %}
 {% if ((2*chunks//stride)//(2**i)) % 2 %}ADD LR7 LR7 LR5 ;;{% endif %}
 {% endif %}
 {% endfor %}
 INC LR7 {{18+2*c}} ; ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.partial}} LR7 ;;
 LD.MULT.CYCLIC LR7 {{cr.partial}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.SUB ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.partial}} LR7 ;;
{% endmacro %}

{% macro pack_tile() %}
 SET LR6 CR0 ; SET LR9 CR0 ; SET LR13 LR1 ;;
 INC LR6 17 ; INC LR13 {{packed_rows}} ;;
 MULT.EE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;
pack_y:
 SET LR5 {{cr.pack_info}}.H ;;
pack_chunk:
 SET LR10 LR5 ; SET LR7 CR0 ; SET LR8 LR11 ;;
 {% if ow > span %}
 SET LR14 CR0 ;; INC LR14 {{span}} ;;
 BLT.S LR10 LR14 pack_load ;;
 SET LR10 LR14 ;;
 {% endif %}
pack_load:
 LD.MULT R0 LR6 {{cr.partial}} ; INC LR6 1 ; DEC LR7 {{sample}} ;;
 LD.MULT R1 LR6 {{cr.partial}} ; INC LR6 1 ; DEC LR8 {{sample}} ;;
pack_lane:
 MULT.EE LR7 CR1 0 LR0 {{full}} {{qi}} ; AGG.SUM LR9 {{cr.pack_info}}.L ; INC LR7 {{sample}} ; DEC LR10 1 ; DEC LR5 1 ;;
 MULT.EE LR8 CR1 0 LR0 {{full}} {{qi}} ; AGG.SUM LR9 {{cr.pack_info}}.L ; INC LR8 {{sample}} ;;
 INC LR9 1 ;;
 BLT.S LR9 LR11 pack_more ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{qo}} {{cr.out0}} LR1 ; SET LR9 CR0 ;;
 MULT.EE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR1 1 ;;
pack_more:
 BLT.S CR0 LR10 pack_lane ;;
 BLT.S CR0 LR5 pack_chunk ;;
 DEC LR4 {{stride}} ;;
 BLT.S CR0 LR4 pack_y ;;
 BEQ LR9 CR0 pack_zero ;;
 {% if out0_d2 % 4 %}
 BLT.S LR3 {{cr.height}}.H pack_full_tail ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.step_tail}}.H {{qo}} {{cr.out0}} LR1 ;;
 INC LR1 1 ; B pack_zero ;;
pack_full_tail:
 {% endif %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{tail}} {{qo}} {{cr.out0}} LR1 ;;
 INC LR1 1 ;;
pack_zero:
 BGE.S LR1 LR13 pack_done ;;
pack_tail:
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.pitch_zero}}.H {{qo}} {{cr.out0}} LR1 ;;
 INC LR1 1 ;;
 BLT.S LR1 LR13 pack_tail ;;
pack_done:
{% endmacro %}

{% macro bias_init() %}
 LD.MULT R0 LR2 {{cr.weights}} ; ADD LR6 LR2 CR1 ;;
 MULT.EE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{cr.weights}} ;;
 MULT.EE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ;;
{% endmacro %}

{% macro wide_panel(tag, n, prev, next) %}
 SET LR8 CR0 ; LD.MULT R0 LR6 {{cr.weights}} ; INC LR6 1 ;;
 DEC LR8 1 ;;
 {% if not single %}
 SET LR9 LR11 ; LD.MULT R1 LR6 {{cr.weights}} ; INC LR6 1 ;;
 DEC LR9 1 ;;
 {% endif %}
 SET LR14 {{'CR0' if single else 'LR11'}} ;;
 INC LR14 {{3*n-2}} ;;
wide_ci_{{tag}}:
 {% if prev and padding %}
 {% if not next and w % 128 == 0 %}ADD LR12 LR11 LR11 ;; INC LR12 128 ;;{% endif %}
 DEC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.in0}} LR12 ;;
 INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.in0}} LR0 ;;
 {% else %}
 LD.MULT.CYCLIC LR7 {{cr.in0}} LR0 ;;
 {% endif %}
 {% for x in range(3) %}
 {% set dx = x - padding %}
  {% set cut = (dx < 0 and not prev) or (dx > 0 and not next and w % 128 == 0) %}
 {% set m = 'LR12' if cut else 'LR0' %}
 {% if cut %}SET LR12 CR0 ;; {{'DEC' if dx > 0 else 'INC'}} LR12 {{dx|abs}} ;;{% endif %}
 {% if dx < 0 %}SUB LR10 LR0 CR1 ;{% elif dx == 0 %}SET LR10 CR0 ;{% elif dx == 1 %}SET LR10 CR1 ;{% else %}INC LR10 1 ;{% endif %}
  {% set mask = 1 if padding and dx == 1 and not next and w % 128 else 0 %}
  MULT.RC.VE LR10 LR8 {{mask}} {{m}} {{full}} {{qi}} ; ACC.ADD
 {% if x == 0 and next %}; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.in0}} LR11{% endif %}
 {% if single and x == 2 %}; BLT.S LR8 LR14 wide_ci_{{tag}}{% endif %}
 ; INC LR8 1
 {% if x == 2 and single %}; ADD LR7 LR7 {{cr.plane}}{% elif x == 1 and next %}; DEC LR7 1{% endif %} ;;
 {% if not single %}
  MULT.RC.VE LR10 LR9 {{mask}} {{m}} {{full}} {{qi}} ; ACC.ADD
 {% if x == 2 %}; BLT.S LR9 LR14 wide_ci_{{tag}} ; ADD LR7 LR7 {{cr.plane}}{% endif %} ; INC LR9 1 ;;
 {% endif %}
 {% endfor %}
{% endmacro %}

{% macro wide_chunk(tag, prev, next) %}
 {% if prev and padding %}ADD LR12 LR11 LR11 ;; INC LR12 128 ;;{% endif %}
 {{bias_init()}}
 SET LR5 LR3 ; SET LR4 LR15 ;;
ky_{{tag}}:
 BLT.S LR5 CR0 skip_{{tag}} ;;
 BGE.S LR5 {{cr.height}}.L skip_{{tag}} ;;
 SET LR7 LR4 ;;
 {# LR10 is the window start. Set shifts once per tap in the MULT word. #}
 {% if cin >= 32 %}
 SET LR13 LR6 ;; INC LR13 {{(cin//32)*(1 if single else 2)}} ;;
panels_{{tag}}:
 {{wide_panel(tag,32,prev,next)}}
 BLT.S LR6 LR13 panels_{{tag}} ;;
 {% endif %}
 {% if cin % 32 %}{{wide_panel(tag ~ '_tail',cin % 32,prev,next)}}{% endif %}
 B advance_{{tag}} ;;
skip_{{tag}}:
 INC LR6 {{((cin+31)//32)*(1 if single else 2)}} ;;
advance_{{tag}}:
 INC LR5 1 ; ADD LR4 LR4 {{cr.pitch_zero}}.L ; ADD LR7 LR3 CR1 ;;
 INC LR7 2 ;;
 BLT.S LR5 LR7 ky_{{tag}} ;;
 {{stage(tag)}}
 INC LR15 1 ;;
{% endmacro %}

{% macro narrow_panel(tag,n) %}
 SET LR8 CR0 ; LD.MULT R0 LR6 {{cr.weights}} ; INC LR6 1 ;;
 {% if ns %}
 DEC LR8 1 ; SET LR14 CR0 ;;
 {% if n > 2 %}INC LR14 {{n-2}} ;;{% elif n == 1 %}DEC LR14 1 ;;{% endif %}
nci_{{tag}}:
 LD.MULT.CYCLIC LR7 {{cr.in0}} LR0 ;;
 MULT.RC.VE LR0 LR8 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR8 1 ; ADD LR7 LR7 {{cr.plane}} ; BLT.S LR8 LR14 nci_{{tag}} ;;
 {% else %}
 SET LR9 LR11 ; LD.MULT R1 LR6 {{cr.weights}} ; INC LR6 1 ;;
 DEC LR8 1 ; DEC LR9 1 ;;
 SET LR14 LR11 ;;
 {% if n > 2 %}INC LR14 {{n-2}} ;;{% elif n == 1 %}DEC LR14 1 ;;{% endif %}
nci_{{tag}}:
 LD.MULT.CYCLIC LR7 {{cr.in0}} LR0 ;;
 MULT.RC.VE LR0 LR8 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR8 1 ;;
 MULT.RC.VE LR0 LR9 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR9 1 ; ADD LR7 LR7 {{cr.plane}} ; BLT.S LR9 LR14 nci_{{tag}} ;;
 {% endif %}
{% endmacro %}

 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 {% if wide and padding and w % 128 %}LD.MASK LR0 {{cr.masks}} ;;{% endif %}
 SET LR11 CR0 ; SET LR12 CR0 ;;
 INC LR11 128 ; INC LR12 255 ;;
 INC LR12 129 ;;
 channel:
 SET LR3 CR0 ; SET LR15 CR0 ;;
 {% if padding %}DEC LR3 1 ; SUB LR15 LR15 {{cr.pitch_zero}}.L ;;{% endif %}
 output_y:
{% if wide %}
  {% for c in range(chunks) %}
  {{wide_chunk(c,c>0,w>(c+1)*128)}}
  {% endfor %}
  DEC LR15 {{chunks}} ;;
{% else %}
 {# Reduce each tap on the input's original lanes. Packed source phases
    differ between vertical taps, so join their sums on output lanes. #}
 SET LR5 LR3 ; SET LR4 CR0 ; ADD LR6 LR2 CR1 ;;
narrow_ky:
 BLT.S LR5 CR0 narrow_skip ;;
 BGE.S LR5 {{cr.height}}.L narrow_skip ;;
  SET LR15 LR5 ;;
 {% for x in range(3) %}
 SET LR7 LR15 ; MULT.EE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;
 {% if cin >= np %}
 SET LR13 LR6 ;; INC LR13 {{(3-stride)*(cin//np)}} ;;
npanel_{{x}}:
 {{narrow_panel(x,np)}}
 BLT.S LR6 LR13 npanel_{{x}} ;;
 {% endif %}
 {% if cin % np %}{{narrow_panel('tail' ~ x,cin % np)}}{% endif %}
 ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.partial}} LR4 ;;
 LD.MULT.CYCLIC LR4 {{cr.partial}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.partial}} LR4 ; INC LR4 1 ;;
 INC LR4 1 ;;
 {% endfor %}
 B narrow_advance ;;
narrow_skip:
 INC LR6 {{3*(3-stride)*((cin+np-1)//np)}} ; INC LR4 6 ;;
narrow_advance:
 ADD LR7 LR3 CR1 ;; INC LR7 1 ;;
 INC LR5 1 ; BLT.S LR5 LR7 narrow_ky ;;

 {{bias_init()}}
 SET LR5 LR3 ; SET LR4 CR0 ;;
 DEC LR4 1 ;;
join_ky:
 BLT.S LR5 CR0 join_skip ;;
 BGE.S LR5 {{cr.height}}.L join_skip ;;
 {% for x in range(3) %}
 {% set lo = [0, (padding-x+stride-1)//stride]|max %}
 {% set hi = [ow, (w-1+padding-x)//stride+1]|min %}
 {% if hi > lo %}
 LD.MULT R0 LR4 {{cr.partial}} ; INC LR4 1 ; SET LR7 CR0 ;;
  LD.MULT R1 LR4 {{cr.partial}} ; INC LR4 1 ; SET LR8 CR0 ;;
 {% if lo %}INC LR7 {{lo}} ;;{% endif %}
 {% set at = lo * stride + x - padding %}
 {% if at %}INC LR8 {{at}} ;;{% endif %}
 ADD LR9 LR8 LR11 ; SET LR14 CR0 ;;
 DEC LR8 {{stride}} ; DEC LR9 {{stride}} ;;
 {% if hi > 1 %}INC LR14 {{hi-1}} ;;{% endif %}
join_x{{x}}:
 MULT.EE LR8 CR1 0 LR0 {{full}} {{qi}} ; AGG.SUM LR7 {{cr.pack_info}}.L ; INC LR8 {{stride}} ;;
 MULT.EE LR9 CR1 0 LR0 {{full}} {{qi}} ; AGG.SUM LR7 {{cr.pack_info}}.L ; INC LR9 {{stride}} ;;
 BLT.S LR7 LR14 join_step{{x}} ;;
 B join_end{{x}} ;;
join_step{{x}}:
 INC LR7 1 ; B join_x{{x}} ;;
join_end{{x}}:
 {% else %}INC LR4 2 ;;{% endif %}
 {% endfor %}
 B join_advance ;;
join_skip:
 INC LR4 6 ;;
join_advance:
 ADD LR7 LR3 CR1 ;; INC LR7 1 ;;
 INC LR5 1 ; BLT.S LR5 LR7 join_ky ;;
  {{stage(0)}}
{% endif %}
 {% if wide and ns %}ADD LR15 LR15 {{cr.pitch_zero}}.L ;;{% endif %}
 {% if wide %}ADD LR15 LR15 {{cr.pitch_zero}}.L ;{% endif %} INC LR3 {{stride}} ;;
 SET LR5 LR3 ; SET LR4 CR0 ;;
 {% if padding %}INC LR5 {{padding}} ;;{% endif %}
 INC.MODP2 LR4 LR5 {{2 if stride == 1 else 3}} ;;
 BGE.S LR3 {{cr.height}}.H flush_tile ;;
 BLT.S CR0 LR4 output_y ;;
flush_tile:
 BNE LR4 CR0 pack_start ;;
 INC LR4 {{4*stride}} ;;
pack_start:
 {{pack_tile()}}
 BLT.S LR3 {{cr.height}}.H output_y ;;
 ADD LR2 LR2 {{cr.step_tail}}.L ;;
 BLT.S LR2 {{cr.weight_end}} channel ;;
 HALT ;;
