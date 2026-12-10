{% set dw = groups == cin == cout %}
{% set ic = (cin+127)//128 %}
{% set oc = (cout+127)//128 %}
{% set ow = (w+2*padding-kw)//stride+1 %}
{% set oh = out0_d2 %}
{% set ds = cr.ds128 ~ '.L' %}
{% set q = cr.qf_weights ~ '.L' %}
{% macro shift(r,n,tag) %}
 {% if n|abs > 255*32 %}
 SET LR14 CR0 ; SET LR15 CR0 ;;
 {% if (n|abs // 255) <= 255 %}INC LR15 {{ n|abs // 255 }} ;;{% else %}{{ shift('LR15', n|abs // 255, tag ~ 'count') }}{% endif %}
 shift_{{ tag }}:
 {{ 'INC' if n>0 else 'DEC' }} {{ r }} 255 ; INC LR14 1 ;;
 BLT.S LR14 LR15 shift_{{ tag }} ;;
 SET LR15 CR0 ;;
 {% if n|abs % 255 %}{{ 'INC' if n>0 else 'DEC' }} {{ r }} {{ n|abs % 255 }} ;;{% endif %}
 {% else %}
 {% for a in range(0, n|abs, 255) %}{{ 'INC' if n>0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-a]|min }} ;;{% endfor %}
 {% endif %}
{% endmacro %}
{% macro digit(src,first=false,last=false) %}
 {{ src }} ; ACC.ADD{{ '.FIRST' if first else '' }}{% if not last %} ; INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0{% endif %} ;;
{% endmacro %}
{% macro dense(c, tag) %}
 {% set lanes = [128,cin-128*c]|min %}
 {% set mul = 'MULT.RC.VE LR0 LR14 0 LR0 ' ~ ds ~ ' ' ~ q %}
 LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR14 CR0 ; SET LR15 CR0 ;;
 {% if lanes <= 32 %}
 INC LR4 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 {% for lane in range(lanes) %}
 {{ mul }} ; ACC.ADD ; INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0{% if not loop.first %} ; INC LR14 1{% endif %} ;;
 {{ digit(mul) }}
 {{ digit(mul,false,loop.last) }}
 {% endfor %}
 INC LR13 1 ;;
 {% else %}
 INC LR4 1 ; INC LR15 {{ lanes - 1 }} ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 dense_{{ tag }}_{{ c }}:
 {{ digit(mul) }}
 {{ digit(mul) }}
 {{ mul }} ; ACC.ADD ; INC LR14 1 ; INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; BLT.S LR14 LR15 dense_{{ tag }}_{{ c }} ;;
 {% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR1 ; SET LR12 CR0 ;;
 INC LR1 128 ; DEC LR12 1 ;;
 {% for i in range(5) %}LD.LUT {{ i }} {{ cr.lut }} LR12 ; INC LR12 1 ;;{% endfor %}
 LD.MULT.CYCLIC LR0 {{ cr.weights }} LR1 ;;
 output_chunk:
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 SET LR8 LR2 ;;
 {% if dw %}SET LR5 LR2 ;;{% endif %}
 pixel:
 SET LR13 LR3 ; SET LR9 LR7 ; SET LR4 LR5 ;;
 {% if padding %}DEC LR9 {{ padding }} ;;{% endif %}
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 {% set bias = 'MULT.RC.VE LR0 CR1 0 LR0 ' ~ ds ~ ' ' ~ q %}
 {{ digit(bias,true) }}
 {{ digit(bias) }}
 {{ digit(bias,false,true) }}
 INC LR13 1 ;;
 {% if padding %}
 {{ shift('LR4',-padding*(w+1)*ic,'pad') }}
 {% endif %}
 SET LR11 LR9 ;;
 INC LR11 {{ kh }} ;;
 kernel_y:
 {% if padding %}BLT.S LR9 CR0 invalid_y ;;{% endif %}
 {% if stride*(oh-1)+kh-1 >= h %}BGE.S LR9 {{ cr.h }} invalid_y ;;{% endif %}
 SET LR10 LR6 ;;
 {% if padding %}DEC LR10 {{ padding }} ;;{% endif %}
 {% for x in range(kw) %}
 {% if padding %}BLT.S LR10 CR0 invalid_x_{{ x }} ;;{% endif %}
 {% if stride*(ow-1)+kw-1-padding >= w %}BGE.S LR10 {{ cr.w }} invalid_x_{{ x }} ;;{% endif %}
 {% if dw %}
 LD.MULT R0 LR4 {{ cr.in0 }} ;;
 INC LR4 {{ ic }} ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 {% set tap = 'MULT.RC.VV LR0 R0 0 LR0 ' ~ ds ~ ' ' ~ q %}
 {{ digit(tap) }}
 {{ digit(tap) }}
 {% if stride == 1 %}
 {{ tap }} ; ACC.ADD ; INC LR13 1 ; INC LR10 1{% if padding or stride*(ow-1)+kw-1-padding >= w %} ; B next_x_{{ x }}{% endif %} ;;
 {% else %}
 {{ digit(tap,false,true) }}
 INC LR13 1 ;;
 {% endif %}
 {% else %}
 {% for c in range(ic) %}{{ dense(c, x) }}{% endfor %}
 {% endif %}
 {% if padding or stride*(ow-1)+kw-1-padding >= w %}
 {% if not dw or stride != 1 %}B next_x_{{ x }} ;;{% endif %}
 invalid_x_{{ x }}:
 INC LR4 {{ ic }}{% if dw and stride == 1 %} ; INC LR10 1{% endif %} ;;
 {{ shift('LR13',3*(1 if dw else cin),'x' ~ x) }}
 next_x_{{ x }}:
 {% endif %}
 {% if not dw or stride != 1 %}INC LR10 1 ;;{% endif %}
 {% endfor %}
 ADD LR4 LR4 {{ cr.window_jump }} ;;
 {% if padding or stride*(oh-1)+kh-1-padding >= h %}
 B next_y ;;
 invalid_y:
 {{ shift('LR4',w*ic,'yinput') }}
 {{ shift('LR13',3*kw*(1 if dw else cin),'yweight') }}
 next_y:
 {% endif %}
 INC LR9 1 ;;
 BLT.S LR9 LR11 kernel_y ;;
 MULT.RC.VE LR1 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX ;;
 ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
 INC LR8 {{ oc }} ; INC LR5 {{ stride*ic }} ; INC LR6 {{ stride }} ;;
 {% if stride == 2 %}
 SET LR14 {{ cr.ow }} ;; ADD LR14 LR14 LR14 ;;
 BLT.S LR6 LR14 pixel ;;
 {% else %}
 BLT.S LR6 {{ cr.ow }} pixel ;;
 {% endif %}
 INC LR7 {{ stride }} ; SET LR6 CR0 ;;
 {{ shift('LR5',stride*(w-ow)*ic,'row') }}
 {% if stride == 2 %}
 SET LR14 {{ cr.oh }} ;; ADD LR14 LR14 LR14 ;;
 BLT.S LR7 LR14 pixel ;;
 {% else %}
 BLT.S LR7 {{ cr.oh }} pixel ;;
 {% endif %}
 INC LR2 1 ; ADD LR3 LR3 {{ cr.weight_block }} ; SET LR15 CR0 ;;
 INC LR15 {{ oc }} ;;
 BLT.S LR2 LR15 output_chunk ;;
 HALT ;;
