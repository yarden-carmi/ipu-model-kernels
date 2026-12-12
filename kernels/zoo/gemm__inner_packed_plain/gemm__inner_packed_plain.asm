{# Spatial-vector MAC from the packed variant, with channel-major input
   strides. Keep each activation resident across a pair of digit MACs. #}
{% set w = cr.w if bias else cr.w_unbiased %}
{% macro mac(scalar, first=false) %}MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% macro next_input() %}ADD LR6 LR6 LR4 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0{% endmacro %}
{% macro block(taps, more) %}
    SET LR2 LR6 ;;
{% for pair in range(2) %}
    SUB LR1 LR0 CR1 ; LD.MULT R0 LR7 {{ w }} ;;
    SET LR14 {{ cr.scalar127 }} ; INC LR7 1 ; LD.MULT R1 LR7 {{ w }} ;;
    {% if pair %}SET LR6 LR2 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;{% endif %}
    INC LR7 1 ;;
    {% for tap in range(taps) %}
    {{ mac('LR1') }} ; INC LR1 1 ;;
    {{ mac('LR14') }} ; INC LR14 1{% if tap + 1 < taps or (pair and more) %} ; {{ next_input() }}{% endif %} ;;
    {% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
batch:
    SET LR8 {{ cr.n }} ; SET LR9 CR0 ;;
feature:
    SET LR10 LR11 ; SET LR13 {{ cr.plane_rows }} ; SET LR15 {{ cr.width_rows }} ;;
pixel:
    SET LR7 LR9 ; SET LR6 LR10 ;;
{% if bias %}
    LD.MULT.CYCLIC LR7 {{ w }} LR0 ;;
    {{ mac('CR1', true) }} ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ w }} LR0 ;;
    {% for digit in range(2) %}
    {{ mac('CR1') }} ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ w }} LR0 ;;
    {% endfor %}
    {{ mac('CR1') }} ; INC LR7 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% endif %}
{% if k > 32 %}
    SET LR3 {{ cr.loop_count }} ;;
block_loop:
    {{ block(32, true) }}
    DEC LR3 1 ; BNE LR3 CR1 block_loop ;;
{% endif %}
    {{ block((k - 1) % 32 + 1, false) }}
{% if out0_d2 % 2 and out0_d3 <= 64 %}
    BNE LR13 CR1 normal_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.final_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; B advance ;;
normal_tail:
{% endif %}
{% if out0_d3 * 2 > 128 and (out0_d3 * 2) % 128 %}
    BEQ LR15 CR1 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; DEC LR15 1 ; B advance ;;
tail:
    SET LR15 {{ cr.width_rows }} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dot_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
advance:
    INC LR5 1 ; INC LR10 1 ; DEC LR13 1 ;;
    BNE LR13 CR0 pixel ;;
    SET LR9 LR7 ; DEC LR8 1 ;;
    BNE LR8 CR0 feature ;;
    SET LR6 CR0 ;;
{% for part in range((k + 254) // 255) %}
    INC LR6 {{ [255, k - part * 255] | min }} ;;
{% endfor %}
batch_advance:
    ADD LR11 LR11 LR4 ; DEC LR6 1 ; BNE LR6 CR0 batch_advance ;;
    DEC LR12 1 ;;
    BNE LR12 CR0 batch ;;
    HALT ;;
