{% set dw = groups == cin == cout %}
{% set ic = (cin+127)//128 %}
{% set oc = (cout+127)//128 %}
{% set ow = (w+2*padding-kw)//stride+1 %}
{% set oh = (h+2*padding-kh)//stride+1 %}
{% set ds = cr.ds128 ~ '.L' %}
{% set q = cr.qf_weights ~ '.L' %}
{% set unroll = not dw and padding == 0 and cin <= 8 and kh * kw <= 9 %}
{% set packed = padding == 0 and cin == 3 and cout <= 16 and groups == 1 and kh == kw == 3 %}
{% set tap_rows = 3*(1 if dw else cin) %}
{% set unroll_dw = dw and kw <= 5 %}
{% macro depthwise_tap(x, interior=false) %}
 {% if not interior and x < padding %}BLT.S LR10 CR0 skip_tap_{{ x }} ;;{% endif %}
 {% if not interior and stride*(ow-1)+x-padding >= w %}BGE.S LR10 {{ cr.w }} skip_tap_{{ x }} ;;{% endif %}
 LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR10 1 ;;
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR4 {{ ic }} ;;
 {% set tap = 'MULT.RC.VV LR0 R0 0 LR0 ' ~ ds ~ ' ' ~ q %}
 {{ digit(tap) }}
 {{ digit(tap) }}
 {{ tap }} ; ACC.ADD ; INC LR13 1 ;;
 {% if not interior %}tap_done_{{ x }}:{% endif %}
{% endmacro %}
{% macro interior_y() %}
 interior_kernel_y:
 BLT.S LR9 CR0 interior_invalid_y ;;
 BGE.S LR9 {{ cr.h }} interior_invalid_y ;;
 {% for x in range(kw) %}{{ depthwise_tap(x, true) }}{% endfor %}
 ADD LR4 LR4 {{ cr.window_jump }} ; B interior_next_y ;;
 interior_invalid_y:
 {{ shift('LR4',w*ic) }}
 {{ shift('LR13',tap_rows*kw) }}
 interior_next_y:
 INC LR9 1 ;;
 BLT.S LR9 LR11 interior_kernel_y ;;
 B convolution_done ;;
{% endmacro %}
{% macro shift(r,n) %}
 {% for a in range(0, n|abs, 255) %}
 {{ 'INC' if n>0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-a]|min }} ;;
 {% endfor %}
{% endmacro %}
{% macro digit(src,first=false,last=false) %}
 {{ src }} ; ACC.ADD{{ '.FIRST' if first else '' }}{% if not last %} ; INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0{% endif %} ;;
{% endmacro %}
{% macro dense(c) %}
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
 INC LR4 1 ; INC LR15 {{ lanes }} ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 dense_{{ c }}:
 {{ digit(mul) }}
 {{ digit(mul) }}
 {{ digit(mul,false,true) }}
 INC LR14 1 ; INC LR13 1 ;;
 BGE.S LR14 LR15 dense_end_{{ c }} ;;
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; B dense_{{ c }} ;;
 dense_end_{{ c }}:
 {% endif %}
{% endmacro %}
{# All taps are in bounds on pre-padded tiles. Stream the weight
   digits in their original accumulation order, without tap counters. #}
{% macro tile_tap(jump, last) %}
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0{% if jump %} ; {{ jump }}{% endif %} ; SET LR14 CR0 ;;
 {% set mul = 'MULT.RC.VE LR0 LR14 0 LR0 ' ~ ds ~ ' ' ~ q %}
 {% for lane in range(cin) %}
  {{ digit(mul) }}
  {{ digit(mul) }}
  {{ mul }} ; ACC.ADD ; INC LR13 1{% if not loop.last %} ; INC LR14 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0{% elif not last %} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %} ;;
 {% endfor %}
{% endmacro %}
{# Stream weights one word ahead. The shared low row frees the load slot
   needed to fetch the next input into the other multiplier register.
   LR10 = 256 (packed row); LR12 = 272 (second residual within it). #}
{% macro packed_tap(tap) %}
 {% set src = 'LR0' if tap % 2 == 0 else 'LR1' %}
 {% set dst = 'R1' if tap % 2 == 0 else 'R0' %}
 {% set suffix = ' LR14 0 LR0 ' ~ ds ~ ' ' ~ q %}
 {% set mul = 'MULT.RC.VE LR0' ~ suffix %}
 {{ digit(mul) }}
 {{ digit(mul) }}
 {{ mul }} ; ACC.ADD ; INC LR14 1 ; INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 {{ digit(mul) }}
 {{ mul }} ; ACC.ADD ; INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR10 ;;
 MULT.RC.VE LR10{{ suffix }} ; ACC.ADD ; INC LR14 1 ; INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 {{ digit(mul) }}
 {{ mul }} ; ACC.ADD{% if tap < 8 %} ; {{ 'ADD LR4 LR4 LR11' if tap % 3 == 2 else 'INC LR4 1' }} ; LD.MULT {{ dst }} LR4 {{ cr.in0 }}{% endif %} ;;
 MULT.RC.VE LR12{{ suffix }} ; ACC.ADD{% if tap < 8 %} ; INC LR13 1 ; SET LR14 {{ 'LR1' if src == 'LR0' else 'LR0' }} ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0{% endif %} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR1 ; SET LR12 CR0 ;;
 INC LR1 128 ; DEC LR12 1 ;;
 {% for i in range(5) %}LD.LUT {{ i }} {{ cr.lut }} LR12 ; INC LR12 1 ;;{% endfor %}
 LD.MULT.CYCLIC LR0 {{ cr.weights }} LR1 ;;
 {% if packed %}
 {# Skip the original 3 bias rows and 81 tap rows. #}
 SET LR10 CR0 ; SET LR12 CR0 ; INC LR3 84 ;;
 INC LR10 255 ; INC LR12 255 ; SET LR13 LR3 ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR0 ;;
 INC LR10 1 ; INC LR12 17 ;;
 {% endif %}
 {% if unroll %}SET LR11 {{ cr.w }} ;;{% if kw > 1 %}DEC LR11 {{ kw - 1 }} ;;{% endif %}{% endif %}
 output_chunk:
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 SET LR8 LR2 ;;
 {% if unroll %}SET LR9 {{ cr.ow }} ;; DEC LR9 1 ;;{% endif %}
 {% if dw %}SET LR5 LR2 ;;{% endif %}
 pixel:
 {% if unroll and not packed %}
 SET LR13 LR3 ; SET LR4 LR5 ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR0 ;;
 {% elif not packed %}
 SET LR13 LR3 ; SET LR9 LR7 ; SET LR4 LR5 ;;
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 {% endif %}
 {% set bias = 'MULT.RC.VE LR0 CR1 0 LR0 ' ~ ds ~ ' ' ~ q %}
 {% if packed %}
 {{ bias }} ; ACC.ADD.FIRST ; SET LR4 LR5 ; INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 {% else %}{{ digit(bias,true) }}{% endif %}
 {{ digit(bias) }}
 {% if packed %}
 {{ bias }} ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR14 CR0 ;;
 INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 {% for tap in range(9) %}{{ packed_tap(tap) }}{% endfor %}
 {% elif unroll %}
 {# Load the first tap during the final bias multiply. #}
 {{ bias }} ; ACC.ADD ; INC LR13 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
 {% for tap in range(kh * kw) %}
 {% set jump = '' if loop.last else ('ADD LR4 LR4 LR11' if tap % kw == kw - 1 else 'INC LR4 1') %}
 {{ tile_tap(jump, loop.last) }}
 {% endfor %}
 {% else %}
 {{ digit(bias,false,true) }}
 INC LR13 1 ;;
 {% if padding %}
 DEC LR9 {{ padding }} ;;
 {{ shift('LR4',-padding*(w+1)*ic) }}
 {% endif %}
 SET LR11 LR9 ;;
 INC LR11 {{ kh }} ;;
 {% if dw and kw == 5 and kh == 5 and padding == 2 and stride == 1 and w == 14 %}
 SET LR10 CR0 ;;
 INC LR10 2 ;;
 INC LR10 10 ; BLT.S LR6 LR10 kernel_y ;;
 BGE.S LR6 LR10 kernel_y ;;
 {{ interior_y() }}
 {% endif %}
 kernel_y:
 {% if padding %}BLT.S LR9 CR0 invalid_y ;;{% endif %}
 {% if stride*(oh-1)+kh-1-padding >= h %}BGE.S LR9 {{ cr.h }} invalid_y ;;{% endif %}
 SET LR10 LR6 ;;
 {% if padding %}DEC LR10 {{ padding }} ;;{% endif %}
 {% if unroll_dw %}
 {# Traverse channel vectors in place; only boundary taps need guards. #}
 {% for x in range(kw) %}{{ depthwise_tap(x) }}{% endfor %}
 {% else %}
 SET LR12 LR10 ;;
 INC LR12 {{ kw }} ;;
 kernel_x:
 {% if padding %}BLT.S LR10 CR0 invalid_x ;;{% endif %}
 {% if stride*(ow-1)+kw-1-padding >= w %}BGE.S LR10 {{ cr.w }} invalid_x ;;{% endif %}
 {% if dw %}
 LD.MULT R0 LR4 {{ cr.in0 }} ;;
 INC LR4 {{ ic }} ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 {% set tap = 'MULT.RC.VV LR0 R0 0 LR0 ' ~ ds ~ ' ' ~ q %}
 {{ digit(tap) }}
 {{ digit(tap) }}
 {{ digit(tap,false,true) }}
 INC LR13 1 ;;
 {% else %}
 {% for c in range(ic) %}{{ dense(c) }}{% endfor %}
 {% endif %}
 {% if padding or stride*(ow-1)+kw-1-padding >= w %}
 B next_x ;;
 invalid_x:
 INC LR4 {{ ic }} ;;
 {{ shift('LR13',tap_rows) }}
 next_x:
 {% endif %}
 INC LR10 1 ;;
 BLT.S LR10 LR12 kernel_x ;;
 {% endif %}
 ADD LR4 LR4 {{ cr.window_jump }} ;;
 {% if padding or stride*(oh-1)+kh-1-padding >= h %}
 B next_y ;;
 invalid_y:
 {{ shift('LR4',w*ic) }}
 {{ shift('LR13',tap_rows*kw) }}
 next_y:
 {% endif %}
 INC LR9 1 ;;
 BLT.S LR9 LR11 kernel_y ;;
 {% endif %}
 convolution_done:
 MULT.RC.VE LR1 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{ cr.ds128 ~ '.H' if packed else ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8{% if packed %} ; SET LR13 LR3 ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR0{% endif %} ;;
 INC LR8 {{ oc }} ; INC LR5 {{ stride*ic }} ; INC LR6 {{ 1 if unroll else stride }}{% if unroll %} ; BLT.S LR6 LR9 pixel{% endif %} ;;
 {% if stride == 2 and not unroll %}
 SET LR14 {{ cr.ow }} ;; ADD LR14 LR14 LR14 ;;
 BLT.S LR6 LR14 pixel ;;
 {% elif not unroll %}
 BLT.S LR6 {{ cr.ow }} pixel ;;
 {% endif %}
 INC LR7 {{ 1 if unroll else stride }} ; SET LR6 CR0 ;;
 {{ shift('LR5',stride*(w-ow)*ic) }}
 {% if stride == 2 and not unroll %}
 SET LR14 {{ cr.oh }} ;; ADD LR14 LR14 LR14 ;;
 BLT.S LR7 LR14 pixel ;;
 {% else %}
 BLT.S LR7 {{ cr.oh }} pixel ;;
 {% endif %}
 INC LR2 1 ; ADD LR3 LR3 {{ cr.weight_block }} ; SET LR15 CR0 ;;
 INC LR15 {{ oc }} ;;
 BLT.S LR2 LR15 output_chunk ;;
 HALT ;;
 {% if unroll_dw %}
 {% for x in range(kw) %}
 {% if x < padding or stride*(ow-1)+x-padding >= w %}
 skip_tap_{{ x }}:
 INC LR4 {{ ic }} ; INC LR10 1 ; INC LR13 3 ; B tap_done_{{ x }} ;;
 {% endif %}
 {% endfor %}
 {% endif %}
