{% macro group(tag, count, ds) %}
    LD.MULT R0 LR13 {{ cr.b }} ; INC LR13 1 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    SET LR15 CR0 ;; INC LR15 {{ count - 1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{{ tag }}_lane:
    SET LR4 LR2 ; SET LR5 LR3 ;{% if (k + 127) // 128 > 32 %} SET LR9 {{ cr.step }} ;{% endif %} ;;
    DEC LR4 1 ; DEC LR5 1 ;;
{% if (k + 127) // 128 <= 32 %}
{% for chunk in range((k + 127) // 128) %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ;;
{% endfor %}
{% else %}
{{ tag }}_dot:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; DEC LR9 1 ; BNE LR9 CR1 {{ tag }}_dot ;;
{% endif %}
    ADD LR2 LR2 {{ cr.step }} ; INC LR10 1 ; INC LR1 1 ;;
    BNE LR10 {{ cr.lanes }} {{ tag }}_next ;;
    SET LR10 CR0 ; SET LR2 LR14 ; ADD LR3 LR3 {{ cr.step }} ;;
{{ tag }}_next:
    INC LR12 1 ; BLT.S LR12 LR15 {{ tag }}_lane ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR6 CR0 ; SET LR14 CR0 ;;
    SET LR7 {{ cr.batches }} ; DEC LR6 1 ;;
batch:
    SET LR2 LR14 ; SET LR3 CR0 ; SET LR10 CR0 ;;
    SET LR13 CR0 ; SET LR8 CR0 ;; DEC LR13 1 ;;
{% if (in0_d1 * n) // 128 %}
full_group:
    {{ group('full', 128, cr.full) }}
    INC LR8 1 ; BLT.S LR8 {{ cr.full_limit }} full_group ;;
{% endif %}
{% if (in0_d1 * n) % 128 %}
    {{ group('tail', (in0_d1 * n) % 128, cr.tail) }}
{% endif %}
    ADD LR14 LR14 {{ cr.batch_step }} ; DEC LR7 1 ; BNE LR7 CR1 batch ;;
    HALT ;;
