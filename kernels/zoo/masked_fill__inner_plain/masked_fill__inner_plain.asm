{% set d = cr.full ~ '.L' %}
{% set fq = cr.qf_one ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set mq = cr.qf_in1 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro store(ds, base, row, fmt, act='identity') -%}
ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ fmt }} {{ base }} {{ row }}
{%- endmacro %}
{% macro edge(ds) %}
    LD.MULT R0 LR3 {{ cr.border }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ cr.qf_border }}.L ; ACC.ADD.FIRST ; {{ store(ds, cr.out0, 'LR2', oq, act_out0 | default('identity')) }} ;;
    INC LR3 1 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
row:
    ADD LR4 LR1 LR10 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 {{ cr.ulp }} 0 LR0 {{ d }} {{ mq }} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 {{ cr.ulp }} 0 LR0 {{ d }} {{ mq }} ; ACC.MAX ; LD.MULT R0 LR0 {{ cr.one }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ fq }} ; ACC.SUB ; {{ store(d, cr.work, 'LR0', fq, 'relu6') }} ;;
    LD.MULT R0 LR0 {{ cr.one }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ fq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ fq }} ; ACC.SUB ; {{ store(d, cr.work, 'LR0', iq, 'relu') }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.one }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ fq }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ fq }} ; ACC.ADD ; LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.SUB ; {{ store(d, cr.work, 'LR0', iq) }} ;;
    # Use 1/2-coded masks so an all-clear row never encodes a large
    # multiply's input as NX8 zero. The four differences produce the
    # largest negative magnitude on the e1 output grid.
    LD.MULT R0 LR0 {{ cr.one }} ;;
    LD.MULT R1 LR0 {{ cr.work }} ;;
    {% for i in range(4) %}
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ d }} {{ fq }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
    MULT.VE LR13 {{ cr.gain }} 0 LR0 {{ d }} {{ iq }} ; ACC.SUB {% if loop.last %}; LD.MULT R0 LR1 {{ cr.in0 }} {% endif %};;
    {% endfor %}
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ iq }} ; ACC.ADD ; {{ store(d, cr.out0, 'LR2', oq, act_out0 | default('identity')) }} ;;
    INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR1 LR4 chunk ;;
    {{ edge(cr.full ~ '.H') }}
    BLT.S LR3 LR12 row ;;
    ADD LR4 LR3 LR11 ;;
bottom:
    {{ edge(d) }}
    BLT.S LR3 LR4 bottom ;;
    HALT ;;
