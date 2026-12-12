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
 {% if single and not prev %}
 LD.MULT.CYCLIC LR7 {{cr.in0}} LR0 ; SET LR9 LR7 ;;
 {% endif %}
 wide_ci_{{tag}}:
 {% if prev and padding %}
 {% if not next and w % 128 == 0 %}ADD LR12 LR11 LR11 ;; INC LR12 128 ;;{% endif %}
 DEC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.in0}} LR12 ;;
 INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.in0}} LR0 ;;
 {% elif not single or prev %}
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
  {% if single and not prev and x == 2 %}; LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ; ADD LR9 LR9 {{cr.plane}}{% endif %}
 {% if single and x == 2 %}; BLT.S LR8 LR14 wide_ci_{{tag}}{% endif %}
 ; INC LR8 1
 {% if x == 2 and single and prev %}; ADD LR7 LR7 {{cr.plane}}{% elif x == 1 and next %}; {{'ADD LR7 LR9 ' ~ cr.plane if single and not prev else 'DEC LR7 1'}}{% endif %} ;;
 {% if not single %}
  MULT.RC.VE LR10 LR9 {{mask}} {{m}} {{full}} {{qi}} ; ACC.ADD
 {% if x == 2 %}; BLT.S LR9 LR14 wide_ci_{{tag}} ; ADD LR7 LR7 {{cr.plane}}{% endif %} ; INC LR9 1 ;;
 {% endif %}
 {% endfor %}
{% endmacro %}

{% macro wide_chunk(tag, prev, next, ds, phase) %}
 {% if prev and padding %}ADD LR12 LR11 LR11 ;; INC LR12 128 ;;{% endif %}
 {{bias_init()}}
 SET LR5 LR3 ; SET LR4 LR15 ;;
ky_{{tag}}:
 BLT.S LR5 CR0 skip_{{tag}} ;;
 BGE.S LR5 {{cr.height}}.L skip_{{tag}} ;;
 SET LR7 LR4 ;;
 {# LR10 is the window start. Set shifts once per tap in the MULT word. #}
 {% if cin >= 32 and cin // 32 <= 16 %}
 {% for p in range(cin // 32) %}{{wide_panel(tag ~ '_p' ~ p,32,prev,next)}}{% endfor %}
 {% elif cin >= 32 %}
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
 INC LR5 1 ; ADD LR4 LR4 {{cr.pitch}} ; ADD LR7 LR3 CR1 ;;
 INC LR7 2 ;;
 BLT.S LR5 LR7 ky_{{tag}} ;;
 {% if ns %}
 SET LR4 CR0 {% if phase %}; INC LR4 2{% endif %} ;;
 ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.partial}} LR4 ;;
 LD.MULT.CYCLIC LR4 {{cr.partial}} LR0 ; INC LR4 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.partial}} LR4 ; INC LR15 1 ;;
 {% else %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{qo}} {{cr.out0}} LR1 ; INC LR1 1 ; INC LR15 1 ;;
 {% endif %}
{% endmacro %}

{# Wide stride two: join the even lanes of up to two completed chunks.
   Retain both digits so the intermediate store adds no NX8-sized rounding. #}
{% macro join_wide(tag, count, ds) %}
 SET LR4 CR0 ; SET LR7 CR0 ;;
 DEC LR7 1 ;;
 {% for phase in range((count+63)//64) %}
 {% set end = [count,64*(phase+1)]|min %}
 LD.MULT R0 LR4 {{cr.partial}} ; INC LR4 1 ; SET LR8 CR0 ;;
 LD.MULT R1 LR4 {{cr.partial}} ; INC LR4 1 ; SET LR9 LR11 ;;
 SET LR14 CR0 ; DEC LR8 2 ; DEC LR9 2 ;;
 {% if end > 1 %}INC LR14 {{end-1}} ;;{% endif %}
 gather_{{tag}}_{{phase}}:
 MULT.EE LR8 CR1 0 LR0 {{full}} {{qi}} ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ; INC LR8 2 ;;
 MULT.EE LR9 CR1 0 LR0 {{full}} {{qi}} ; AGG.SUM LR7 {{cr.one}}.L ; INC LR9 2 ; BLT.S LR7 LR14 gather_{{tag}}_{{phase}} ;;
 {% endfor %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{qo}} {{cr.out0}} LR1 ; INC LR1 1 ;;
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
 DEC LR1 1 ;;
 SET LR3 CR0 ; SET LR15 CR0 ;;
 {% if padding %}DEC LR3 1 ; SUB LR15 LR15 {{cr.pitch}} ;;{% endif %}
 output_y:
 SET LR2 CR0 ;;
 channel:
{% if wide %}
  {% set chunks = ((ow-1)*stride+128)//128 %}
  {% for c in range(chunks) %}
  {{wide_chunk(c,c>0,w>(c+1)*128,tail if c==chunks-1 else full,c%2)}}
  {% if ns and (c%2 or c==chunks-1) %}
  {{join_wide(c,[128,ow-(c//2)*128]|min,tail if c==chunks-1 else full)}}
  {% endif %}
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
 MULT.EE LR8 CR1 0 LR0 {{full}} {{qi}} ; AGG.SUM LR7 {{cr.one}}.L ; INC LR8 {{stride}} ;;
 MULT.EE LR9 CR1 0 LR0 {{full}} {{qi}} ; AGG.SUM LR7 {{cr.one}}.L ; INC LR9 {{stride}} ;;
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
  ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{tail}} {{qo}} {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endif %}
 ADD LR2 LR2 {{cr.coeff_step}} ;;
 BLT.S LR2 {{cr.weight_end}} channel ;;
 {% if wide and ns %}ADD LR15 LR15 {{cr.pitch}} ;;{% endif %}
 {% if wide %}ADD LR15 LR15 {{cr.pitch}} ;{% endif %} INC LR3 {{stride}} ;;
 BLT.S LR3 {{cr.height}}.H output_y ;;
 HALT ;;
