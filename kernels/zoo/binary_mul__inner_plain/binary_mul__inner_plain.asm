{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% macro row(ds, prefetch, control) %}
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
    ; INC LR4 1 ; INC LR1 1
    {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}
    {{ control }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ; SET LR3 CR0 ; BEQ LR15 CR0 dense ;;
    INC LR3 3 ;;
    BEQ LR3 {{ cr.chunks }} three_setup ;;
group:
    SET LR3 CR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    BEQ LR3 {{ cr.chunks }} partial ;;
chunk:
    {{ row(full, true, '; INC LR3 1 ; BLT.S LR3 ' ~ cr.last_chunk ~ ' chunk') }}
partial:
    {{ row(tail, false, '; INC LR2 1 ; BLT.S LR2 ' ~ cr.last_group ~ ' group') }}
    HALT ;;
three_setup:
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR2 {{ cr.last_group }} three_last ;;
three_loop:
    {{ row(full, true, '') }}
    {{ row(full, true, '') }}
    {{ row(tail, true, '; INC LR2 1 ; BLT.S LR2 ' ~ cr.three_limit ~ ' three_loop') }}
three_last:
    {{ row(full, true, '') }}
    {{ row(full, true, '') }}
    {{ row(tail, false, '; HALT') }}
dense:
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR1 {{ cr.last_row }} final_row ;;
stream:
    {{ row(full, true, '; BLT.S LR1 ' ~ cr.penultimate_row ~ ' stream') }}
final_row:
    {{ row(full, false, '; HALT') }}
