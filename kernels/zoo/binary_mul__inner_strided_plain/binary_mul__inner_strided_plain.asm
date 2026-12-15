{# Bias enters R_ACC via a unit multiply; the split scale retains affine precision. #}
{% macro affine(next_load, update, branch) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ update }} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ADD LR11 LR11 {{ cr.out_step }} ; {% if next_load %}{{ next_load }} ; {% endif %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; {{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR14 {{ cr.pixel_last }} ;;
    INC LR1 128 ; INC LR2 128 ;;
    INC LR2 128 ;;
chunk:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
{% for batch in range(in0_d0) %}
    SET LR10 LR6 ; SET LR11 LR6 ; SET LR12 CR0 ;;
{% if batch %}
{% for i in range(batch) %}    ADD LR10 LR10 {{ cr.batch_rows }} ; ADD LR11 LR11 {{ cr.blocks }} ;;
{% endfor %}{% endif %}
    SUB LR11 LR11 {{ cr.out_step }} ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ; BEQ LR14 CR0 tail_{{ batch }} ;;
pixel_{{ batch }}:
    {{ affine('ADD LR10 LR10 ' ~ cr.blocks ~ ' ; LD.MULT R0 LR10 ' ~ cr.in0, 'INC LR12 1', 'BLT.S LR12 LR14 pixel_' ~ batch) }}
tail_{{ batch }}:
    {{ affine('', 'SET LR12 CR0', 'B done_' ~ batch) }}
done_{{ batch }}:
{% endfor %}
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.blocks }} chunk ;;
    HALT ;;
