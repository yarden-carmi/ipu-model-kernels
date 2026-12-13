{# Reduce each dot product over K, aggregating columns into output lanes. #}
{% macro dot(first, tag) %}
{% if k <= 128 %}
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.RC.VV LR9 R0 0 LR9 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.ktail }}.L ; INC LR4 1 ;;
{% else %}
    SET LR5 LR0 ; SET LR6 {{ cr.achunks }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR9 ;;
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.RC.VV LR9 R0 0 LR9 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.ktail if k <= 128 else cr.full }}.L ; INC LR5 1 ; INC LR4 1 ; DEC LR6 1 ;;
    BEQ LR6 CR0 {{ tag }}_end ;;
{{ tag }}_k:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR9 ;;
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    BEQ LR6 CR1 {{ tag }}_last ;;
    MULT.RC.VV LR9 R0 0 LR9 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR5 1 ; INC LR4 1 ; DEC LR6 1 ; BNE LR6 CR1 {{ tag }}_k ;;
    B {{ tag }}_k ;;
{{ tag }}_last:
    MULT.RC.VV LR9 R0 0 LR9 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.ktail }}.L ; INC LR4 1 ;;
{{ tag }}_end:
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; SET LR9 CR0 ; DEC LR2 1 ;;
batch:
    SET LR10 {{ cr.m }} ;;
row:
{% if k <= 128 %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR9 ;;
{% endif %}
    SET LR4 LR1 ; SET LR11 {{ cr.n }} ;;
tile:
    SET LR7 CR0 ;;
    {{ dot(true, 'first') }}
    INC LR7 1 ; DEC LR11 1 ; BEQ LR11 CR1 tail ;;
column:
    {{ dot(true, 'next') }}
    INC LR7 1 ; DEC LR11 1 ; BEQ LR11 CR1 tail ;;
    BLT.S LR7 {{ cr.lanes }} column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; ADD LR0 LR0 {{ cr.achunks }} ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    ADD LR1 LR1 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;
