{# Dot products are accumulated into consecutive lanes of the packed output. #}
{% macro product(slot) %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    INC LR1 128 ; SET LR9 {{ cr.out0_d0 }} ; SET LR5 CR0 ;;
    DEC LR7 1 ; DEC LR5 1 ; SET LR15 LR1 ;;
    DEC LR15 1 ;;
batch:
    SET LR10 CR0 ; SET LR11 {{ cr.out0_d2 }} ; SET LR14 CR0 ;;
    SET LR2 CR0 ; SET LR6 CR0 ;;
    DEC LR10 1 ; DEC LR14 1 ;;
feature:
    SET LR12 LR5 ; SET LR13 {{ cr.out0_d1 }} ; LD.MULT R1 LR14 {{ cr.b }} ; INC LR14 1 ;;
    SET LR4 LR10 ;;
position:
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.full }}.L ; SET LR3 LR12 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
{% for j in range((k + 127) // 128) %}
    {{ product('LR0') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ product('LR0') }}{% if not loop.last %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1{% else %} ; SET LR12 LR3 ; DEC LR13 1{% endif %} ;;
{% if not loop.last %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% endif %}
{% endfor %}
    INC LR2 1 ; SET LR4 LR10 ; BLT.S LR2 LR15 position_check ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; SET LR2 CR0 ;;
position_check:
    BNE LR13 CR0 position ;;
    ADD LR10 LR10 {{ cr.wstep }} ; DEC LR11 1 ; INC LR6 1 ;;
    BEQ LR11 CR0 last_feature ;;
    B pair_done ;;
    BEQ LR2 CR0 pair_done ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.single_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; SET LR2 CR0 ;;
pair_done:
    BEQ LR2 CR0 feature ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.single_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; SET LR2 CR0 ; B feature ;;
last_feature:
    BEQ LR2 CR0 next_batch ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.single_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
next_batch:
    SET LR5 LR12 ; DEC LR9 1 ; BNE LR9 CR1 batch ;;
    HALT ;;
