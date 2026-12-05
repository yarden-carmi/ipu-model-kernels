{% set ib = (in0_d1 + 127) // 128 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro value(reg, n) %}
 SET {{reg}} CR0 ;;
 {% set sign = 'INC' if n >= 0 else 'DEC' %}
 {% set mag = n|abs %}
 {% if mag > 255 %}
   {% for bit in range(24, 0, -1) %}
     {% if 128 <= mag // (2 ** bit) <= 255 %}
       {{sign}} {{reg}} {{mag // (2 ** bit)}} ;;
       {% for i in range(bit - 1, -1, -1) %}
         ADD {{reg}} {{reg}} {{reg}} ;;
         {% if (mag // (2 ** i)) % 2 %}{{sign}} {{reg}} 1 ;;{% endif %}
       {% endfor %}
     {% endif %}
   {% endfor %}
 {% elif mag %}{{sign}} {{reg}} {{mag}} ;;{% endif %}
{% endmacro %}
{% macro tap(y,x) %}
 SET LR6 LR10 ; SET LR7 LR11 ; SET LR4 LR9 ;;
 {% if y-padding < 0 %}DEC LR6 {{padding-y}} ; SUB LR4 LR4 {{cr.pitch}} ;;{% elif y-padding > 0 %}INC LR6 {{y-padding}} ; ADD LR4 LR4 {{cr.pitch}} ;;{% endif %}
 {% if x-padding < 0 %}DEC LR7 {{padding-x}} ; DEC LR4 {{ib*(padding-x)}} ;;{% elif x-padding > 0 %}INC LR7 {{x-padding}} ; INC LR4 {{ib*(x-padding)}} ;;{% endif %}
 {% set standard = kh == 3 and kw == 3 and padding == 1 %}
 {% if not standard or y < padding %}BLT.S LR6 CR0 skip_{{y}}_{{x}} ;;{% endif %}
 {% if not standard or y > padding %}BGE.S LR6 {{cr.input_hw}}.H skip_{{y}}_{{x}} ;;{% endif %}
 {% if not standard or x < padding %}BLT.S LR7 CR0 skip_{{y}}_{{x}} ;;{% endif %}
 {% if not standard or x > padding %}BGE.S LR7 {{cr.input_hw}}.L skip_{{y}}_{{x}} ;;{% endif %}
 LD.MULT R0 LR4 {{cr.in0}} ;;
 {% for b in range(ib) %}
 LD.MULT.CYCLIC LR5 {{cr.weights}} LR12 ; INC LR4 1 ;;
 MULT.RC.VV LR12 R0 0 LR12 {{ds}} {{qi}} ; AGG.SUM LR3 {{ds}} ; INC LR5 1{% if not loop.last %} ; LD.MULT R0 LR4 {{cr.in0}}{% endif %} ;;
 {% endfor %}
 B end_{{y}}_{{x}} ;;
 skip_{{y}}_{{x}}:
 INC LR5 {{ib}} ;;
 end_{{y}}_{{x}}:
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR12 CR0 ;;
 {{value('LR13', 128 if out0_d2*out0_d3 >= 128 else out0_d2*out0_d3)}}
 {{value('LR14', out0_d2*stride)}}
 {{value('LR15', out0_d3*stride)}}
 channel:
 SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
 tile:
 SET LR3 CR0 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR12 ;;
 MULT.RC.VE LR12 CR1 0 LR12 {{ds}} {{qi}} ; ACC.ADD.FIRST ;;
 pixel:
 SET LR5 LR1 ;;
 INC LR5 1 ;;
 {% for y in range(kh) %}{% for x in range(kw) %}{{tap(y,x)}}{% endfor %}{% endfor %}
 INC LR3 1 ; INC LR11 {{stride}} ; INC LR9 {{stride*ib}} ;;
 BLT.S LR11 LR15 no_wrap ;;
 SET LR11 CR0 ; INC LR10 {{stride}} ;;
 {{value('LR8', (in0_d3-out0_d3)*stride*ib)}}
 ADD LR9 LR9 LR8 ;;
 no_wrap:
 BLT.S LR3 LR13 pixel ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR2 ;;
 INC LR2 1 ;;
 BLT.S LR10 LR14 tile ;;
 INC LR0 1 ; INC LR1 {{1+kh*kw*ib}} ;;
 {{value('LR8', out0_d1)}}
 BLT.S LR0 LR8 channel ;;
 HALT ;;
