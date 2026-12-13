{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro mac(extra='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR7 {{ f }} {{ extra }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 {{ cr.minusone }} ;;
    SET LR10 LR11 ; SET LR13 CR0 ;;
batch:
    SET LR9 {{ cr.in0_d2 }} ;;
row:
    SET LR6 LR15 ; SET LR4 LR13 ; SET LR7 CR0 ;;
    DEC LR4 1 ;;
channel:
    SET LR2 LR8 ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
{% if (4 * in0_d1 + 127) // 128 == 1 %}
    MULT.EE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; SET LR12 {{ cr.width_less }} ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
{% if in0_d3 > 1 %}
spatial:
    {{ mac('; LD.MULT R0 LR4 ' ~ cr.w ~ ' ; INC LR4 1 ; ADD LR2 LR2 LR1 ; DEC LR12 1') }}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; BNE LR12 CR0 spatial ;;
{% endif %}
    {{ mac() }}
{% else %}
    MULT.EE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; SET LR12 {{ cr.width_less }} ;;
    INC LR12 1 ;;
spatial:
    SET LR11 LR14 ;;
lane_row:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    {{ mac('; DEC LR11 1 ; BNE LR11 CR1 lane_row') }}
    ADD LR2 LR2 LR1 ; DEC LR12 1 ; BNE LR12 CR1 spatial ;;
{% endif %}
    DEC LR6 1 ; BEQ LR7 {{ cr.last }} store_full ;;
    INC LR7 1 ; BNE LR6 CR0 channel ;;
{% if n % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endif %}
    B row_done ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR7 CR0 ; BNE LR6 CR0 channel ;;
row_done:
    ADD LR13 LR13 {{ cr.slotstep }} ; DEC LR9 1 ; BEQ LR13 {{ cr.slotend }} next_group ;;
    BNE LR9 CR0 row ;;
    B batch_done ;;
next_group:
    SET LR13 CR0 ; ADD LR8 LR8 LR14 ; BNE LR9 CR0 row ;;
batch_done:
    SET LR13 CR0 ; DEC LR10 1 ; BNE LR10 CR1 next_batch ;;
    HALT ;;
next_batch:
    ADD LR8 LR8 LR3 ; B batch ;;
