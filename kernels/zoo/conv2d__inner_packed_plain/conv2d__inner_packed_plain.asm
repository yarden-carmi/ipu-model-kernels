{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set pairrows = (2 * in0_d3 + 127) // 128 %}
{% set plane = ((in0_d2 + 1) // 2) * pairrows %}
{% macro offset(r, n) %}
{% for i in range(0, n|abs, 255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255, (n|abs)-i]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro tap(ky,kx) %}
{% set tag = ky ~ '_' ~ kx %}
 SET LR6 LR2 ; SET LR7 LR3 ; SET LR9 LR12 ;;
 {{ offset('LR6', ky) }}{{ offset('LR7', kx) }}
 BLT.S LR6 CR0 skip_{{tag}} ;;
 BGE.S LR6 {{ cr.height }} skip_{{tag}} ;;
 BLT.S LR7 CR0 skip_{{tag}} ;;
 BGE.S LR7 {{ cr.width }} skip_{{tag}} ;;
 SET LR8 LR7 ;;
 {% if ky == 1 %}
 BEQ LR10 CR0 even_{{tag}} ;;
 {{ offset('LR9', pairrows) }}
 B lane_done_{{tag}} ;;
 even_{{tag}}:
 {% elif ky == 2 %}
 {{ offset('LR9', pairrows) }}
 BEQ LR10 CR0 lane_done_{{tag}} ;;
 {% else %}
 BEQ LR10 CR0 lane_done_{{tag}} ;;
 {% endif %}
 {% if in0_d3 == 128 %}
 INC LR9 1 ;;
 {% else %}
 {{ offset('LR8', in0_d3) }}
 {% endif %}
 lane_done_{{tag}}:
 SET LR11 CR0 ;;
 channels_{{tag}}:
 LD.MULT R0 LR9 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
 MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
 MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; INC LR11 1 ; {{ 'INC LR9 ' ~ plane if plane <= 255 else 'SET LR15 LR9' }} ;;
 {% if plane > 255 %}{{ offset('LR9', plane) }}{% endif %}
 BLT.S LR11 {{ cr.cin }} channels_{{tag}} ;;
 B end_{{tag}} ;;
 skip_{{tag}}:
 ADD LR5 LR5 {{ cr.tap_rows }} ;;
 end_{{tag}}:
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR12 CR0 ; SET LR10 CR0 ;;
 {% if padding %} DEC LR2 1 ; DEC LR12 {{ pairrows }} ; INC LR10 1 ;; {% endif %}
out_y:
 SET LR3 CR0 ;;
 {{ offset('LR3', -padding) }}
out_x:
 SET LR5 CR0 ; SET LR14 CR0 ;;
block:
 {% if not bias %} LD.MULT R0 LR5 {{ cr.weights }} ;; {% endif %}
 LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
 INC LR5 1 ; MULT.RC.VE LR14 {{ 'CR1' if bias else 'CR0' }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
 {% if bias %}
 LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
 INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
 {% else %}
 INC LR5 1 ;;
 {% endif %}
 {% for ky in range(kh) %}{% for kx in range(kw) %}{{ tap(ky,kx) }}{% endfor %}{% endfor %}
 {% if out0_d1 % 128 %} BEQ LR5 {{ cr.weight_end }} tail ;; {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; BLT.S LR5 {{ cr.weight_end }} block ;;
 {% if out0_d1 % 128 %}
 B next_pixel ;;
tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
next_pixel:
 {% endif %}
 INC LR3 {{ stride }} ;;
 BLT.S LR3 {{ cr.x_end }} out_x ;;
 {% if stride == 2 %}
 {{ offset('LR12', pairrows) }}
 {% else %}
 BEQ LR10 CR0 was_even ;;
 {{ offset('LR12', pairrows) }}
 SET LR10 CR0 ; B parity_done ;;
was_even:
 INC LR10 1 ;;
parity_done:
 {% endif %}
 INC LR2 {{ stride }} ;;
 BLT.S LR2 {{ cr.y_end }} out_y ;;
 HALT ;;
