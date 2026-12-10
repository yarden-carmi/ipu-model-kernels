{% macro dot() %}
    SET LR4 LR6 ; SET LR7 {{ cr.segments }} ;;
    INC LR4 2 ;;
dot_loop:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    {% for p in range(3) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.inputtail }}.L{% if not loop.last %} ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1{% else %} ; DEC LR7 1 ; BNE LR7 CR1 dot_loop{% endif %} ;;
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR6 CR0 ;;
    SET LR10 {{ cr.n }} ;;
channel:
    SET LR8 {{ cr.minusone }} ; SET LR9 {{ cr.tiles }} ;;
{% if out0_d0 > 1 %}
    SET LR13 {{ cr.minusone }} ; SET LR14 CR0 ;;
{% endif %}
tile:
    SET LR12 {{ cr.lastlane }} ; BEQ LR9 CR1 final_count ;;
    SET LR12 {{ cr.minusone }} ;;
    INC LR12 128 ;;
final_count:
    SET LR4 LR6 ;;
    DEC LR4 1 ;;
    {% for p in range(3) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if loop.first %}.FIRST{% endif %}{% if loop.last %} ; SET LR3 CR0 ; SET LR2 LR8{% endif %} ;;
    {% endfor %}
{% if out0_d0 == 1 %}
    SET LR11 CR0 ;;
lane:
    {{ dot() }}
    INC LR3 1 ; INC LR11 1 ; BLT.S LR11 LR12 lane ;;
{% else %}
    SET LR11 CR0 ;;
lane:
    SET LR2 LR13 ;;
    {{ dot() }}
    ADD LR13 LR13 {{ cr.batchstride }} ; INC LR14 1 ;;
    BNE LR14 LR1 no_wrap ;;
    SUB LR13 LR13 LR15 ; SET LR14 CR0 ;;
no_wrap:
    INC LR3 1 ; INC LR11 1 ; BLT.S LR11 LR12 lane ;;
{% endif %}
    DEC LR9 1 ; BEQ LR9 CR1 final_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 LR2 ; B tile ;;
final_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR6 LR4 ; DEC LR10 1 ;;
    INC LR6 1 ; BNE LR10 CR0 channel ;;
    HALT ;;
