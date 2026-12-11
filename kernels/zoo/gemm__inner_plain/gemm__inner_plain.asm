{% if in0_d0 == 1 and in0_d1 == 1 and k % 128 == 0 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.tiles }} ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ; DEC LR5 1 ;;
one_tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 CR0 ; SET LR9 LR14 ;;
    DEC LR2 1 ;;
one_chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
one_lane:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; BLT.S LR3 LR12 one_lane ;;
    DEC LR9 1 ; BNE LR9 CR1 one_chunk ;;
    DEC LR6 1 ; BEQ LR6 CR1 one_last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B one_tile ;;
one_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    HALT ;;
{% else %}
{% set chunks = (k + 127) // 128 %}
{% set slots = ['LR0', 'LR1', 'LR3', 'LR10'] %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
{% macro product(slot, first, last) %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if first and not bias %}.FIRST{% endif %} LR8 {{ cr.full }}.L{% if first and not bias %} ; INC LR8 1{% endif %}{% if not last %} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1{% else %} ; DEC LR7 1 ; BNE LR8 LR12 lane_not_full{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
    INC LR1 128 ;;
    ADD LR3 LR1 LR1 ;;
    ADD LR10 LR3 LR1 ;;
    SET LR12 CR0 ; SET LR15 {{ cr.batches }} ; DEC LR5 1 ;;
    INC LR12 {{ 126 if not bias and chunks == 1 else 127 }} ; DEC LR6 1 ;;
batch:
    SET LR8 CR0 ; SET LR4 CR0 ; SET LR9 {{ cr.n }} ;;
    DEC LR8 1 ; DEC LR4 1 ;;
channel:
    SET LR2 LR6 ; SET LR7 {{ cr.batch_rows }} ;
    {% if bias %}LD.MULT R1 LR4 {{ cr.w }} ;{% endif %} INC LR4 1 ;;
{% if chunks <= 4 %}
    {% for slot in slots[:chunks] %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1 ;;
    {% endfor %}
{% endif %}
pixel:
{% if bias %}
    MULT.EE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; INC LR8 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
{% else %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
{% endif %}
{% if chunks <= 4 %}
    {% for slot in slots[:chunks] %}
    {{ product(slot, loop.first, loop.last) }}
    {% endfor %}
{% else %}
    SET LR11 LR4 ; SET LR13 LR14 ;;
    LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ; INC LR11 1 ;;
    {{ product('LR0', true, false) }}
    DEC LR13 2 ; LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ; INC LR11 1 ;;
dot:
    {{ product('LR0', false, false) }}
    DEC LR13 1 ; LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ; INC LR11 1 ; BNE LR13 CR1 dot ;;
    {{ product('LR0', false, true) }}
{% endif %}
    {{ store(cr.full) }}
    DEC LR8 128 ;;
lane_not_full:
    BNE LR7 CR0 pixel ;;
{% if chunks > 4 %}
    SET LR4 LR11 ;;
{% endif %}
    DEC LR9 1 ; BNE LR9 CR1 channel ;;
{% if out0_d1 * out0_d2 % 128 %}
    {{ store(cr.tail) }}
{% endif %}
    SET LR6 LR2 ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
{% endif %}
