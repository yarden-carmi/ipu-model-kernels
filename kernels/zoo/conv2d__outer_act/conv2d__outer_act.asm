{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{# Input is pixel-major, channels in lanes. Each dot product contributes
   to one output pixel; the output row remains in the accumulator. #}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
 SET LR14 CR0 ; SET LR15 CR0 ;;
 INC LR15 {{ (in0_d1 + 127) // 128 }} ;;
row:
 SET LR2 CR0 ; SET LR6 CR0 ;;
channel:
 SET LR7 LR6 ; SET LR4 CR0 ; SET LR5 LR14 ;;
 {% for part in range(3) %}
 LD.MULT.CYCLIC LR7 {{ cr.weights }} LR0 ;;
 INC LR7 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; {{ 'ACC.ADD.FIRST' if part == 0 else 'ACC.ADD' }} ;;
 {% endfor %}
pixel:
 SET LR7 LR6 ; SET LR8 CR0 ; SET LR11 LR3 ;;
 SET LR10 LR5 ;;
 INC LR7 3 ; SUB LR10 LR10 {{ cr.pad_offset }} ;;
 {% if padding %}DEC LR11 {{ padding }} ;;{% endif %}
ky_loop:
 SET LR12 LR4 ;;
 {% if stride == 2 %}ADD LR12 LR12 LR4 ;;{% endif %}
 {% if padding %}DEC LR12 {{ padding }} ;;{% endif %}
 {% for x in range(kw) %}
 BLT.S LR11 CR0 skip_tap_{{ x }} ;;
 BGE.S LR11 {{ cr.height }} skip_tap_{{ x }} ;;
 BLT.S LR12 CR0 skip_tap_{{ x }} ;;
 BGE.S LR12 {{ cr.width }} skip_tap_{{ x }} ;;
 SET LR13 CR0 ;;
chunk_loop_{{ x }}:
 LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
 INC LR10 1 ;;
 LD.MULT R0 LR7 {{ cr.weights }} ;;
 INC LR7 1 ;;
 {% for part in range(3) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR4 {{ full }}{% if part < 2 %} ; LD.MULT R0 LR7 {{ cr.weights }}{% endif %} ;;
 {% if part < 2 %}INC LR7 1 ;;{% endif %}
 {% endfor %}
 INC LR13 1 ;;
 BLT.S LR13 LR15 chunk_loop_{{ x }} ;;
 B tap_done_{{ x }} ;;
skip_tap_{{ x }}:
 ADD LR7 LR7 {{ cr.tap_rows }} ; ADD LR10 LR10 LR15 ;;
tap_done_{{ x }}:
 INC LR12 1 ;;
 {% endfor %}
 ADD LR10 LR10 {{ cr.row_gap }} ; INC LR11 1 ; INC LR8 1 ;;
 SET LR13 CR0 ;; INC LR13 {{ kh }} ;;
 BLT.S LR8 LR13 ky_loop ;;
 INC LR4 1 ;;
 {% for _ in range(stride) %}ADD LR5 LR5 LR15 ;;{% endfor %}
 BLT.S LR4 {{ cr.out_width }} pixel ;;
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
 {% for _ in range((3 * (1 + kh * kw * ((in0_d1 + 127) // 128))) // 255) %}INC LR6 255 ;;{% endfor %}
 {% if (3 * (1 + kh * kw * ((in0_d1 + 127) // 128))) % 255 %}INC LR6 {{ (3 * (1 + kh * kw * ((in0_d1 + 127) // 128))) % 255 }} ;;{% endif %}
 INC LR2 1 ;;
 SET LR13 CR0 ;; INC LR13 {{ cout if cout <= 255 else 255 }} ;;
 {% if cout > 255 %}{% for _ in range((cout - 255) // 255) %}INC LR13 255 ;;{% endfor %}{% if (cout - 255) % 255 %}INC LR13 {{ (cout - 255) % 255 }} ;;{% endif %}{% endif %}
 BLT.S LR2 LR13 channel ;;
 ADD LR14 LR14 {{ cr.row_step }} ; INC LR3 {{ stride }} ;;
 BLT.S LR3 {{ cr.height }} row ;;
 HALT ;;
