{% macro dot_chunk(count, label) %}
LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ;;
LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% if count > 1 %}
DEC LR3 1 ;;
{{ label }}:
MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S LR3 {{ 'LR11' if count == 128 else 'LR12' }} {{ label }} ;;
{% endif %}
MULT.RC.VE LR0 {{ 'LR13' if count == 128 else 'LR14' }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endmacro %}
SET LR0 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
SET LR8 {{ cr.batch }} ; DEC LR7 1 ; SET LR11 CR0 ;;
INC LR11 125 ; SET LR12 CR0 ; SET LR13 CR0 ;;
{% if k % 128 == 2 %}DEC LR12 1{% else %}INC LR12 {{ [(k - 1) % 128 - 2, 0] | max }}{% endif %} ; INC LR13 127 ; SET LR14 CR0 ;;
INC LR14 {{ (k - 1) % 128 }} ;;
batch:
SET LR9 {{ cr.rows }} ;;
row:
SET LR4 CR0 ; SET LR10 CR0 ;;
DEC LR4 1 ;;
panel:
LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR6 ;;
DEC LR2 1 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% if 0 < k // 128 <= 32 %}
{% for c in range(k // 128) %}
{{ dot_chunk(128, 'full_lane_' ~ c) }}
{% endfor %}
{% elif k // 128 > 32 %}
SET LR15 CR0 ;;
INC LR15 {{ k // 128 }} ;;
chunk:
{{ dot_chunk(128, 'full_lane') }}
DEC LR15 1 ; BNE LR15 CR1 chunk ;;
{% endif %}
{% if k % 128 %}
{{ dot_chunk(k % 128, 'tail_lane') }}
{% endif %}
INC LR10 1 ; BEQ LR10 {{ cr.blocks }} last_panel ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; B panel ;;
last_panel:
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; ADD LR6 LR6 {{ cr.width }} ; DEC LR9 1 ; BNE LR9 CR1 row ;;
DEC LR8 1 ; BNE LR8 CR1 batch ;;
HALT ;;
