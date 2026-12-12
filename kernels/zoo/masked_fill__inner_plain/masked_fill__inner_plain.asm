{% set full = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set mq = cr.qf_in1 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set bq = cr.qf_border ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ oq }} {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endmacro %}
{% macro border(row, ds) %}
    LD.MULT R0 {{ row }} {{ cr.border }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ bq }} ; ACC.ADD.FIRST ;;
    {{ store(ds) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR1 ; SET LR4 CR0 ;;
batch:
    SET LR5 CR0 ;;
row:
    SET LR6 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    # Bias away the tiny decoded zero before clamping nonzero masks to six.
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ mq }} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ mq }} ; ACC.MAX ; LD.MULT R0 LR0 {{ cr.border }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ bq }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ iq }} {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.SUB.FIRST ; LD.MULT R0 LR0 {{ cr.border }} ;;
    # Encode the choice as -1 (keep) or -2 (fill).
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ bq }} ; ACC.MAX ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ bq }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    # Form x's multiplier as gate + 2. Form the sentinel contribution
    # separately, before adding x, so cancellation never rounds away x.
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ bq }} ; ACC.SUB ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ bq }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.work }} LR0 ;;
    MULT.VE LR0 {{ cr.sentinel }} 0 LR0 {{ full }} {{ bq }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.sentinel }} 0 LR0 {{ full }} {{ bq }} ; ACC.ADD ;;
    MULT.RC.VE LR0 {{ cr.sentinel }} 0 LR0 {{ full }} {{ iq }} ; ACC.SUB ;;
    MULT.RC.VE LR0 {{ cr.sentinel }} 0 LR0 {{ full }} {{ iq }} ; ACC.SUB ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; INC LR6 1 ;;
{% if in0_d2 % 128 != 0 %}
    BGE.S LR6 {{ cr.ki }} append_lane ;;
{% endif %}
    {{ store(full) }}
    BLT.S LR6 {{ cr.ki }} chunk ;;
{% if in0_d2 % 128 == 0 %}
    {{ border('LR3', tail) }}
{% else %}
    B row_end ;;
append_lane:
    LD.MULT R0 LR3 {{ cr.border }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ bq }} ; ACC.ADD ;;
    {{ store(tail) }}
row_end:
{% endif %}
    INC LR3 1 ; INC LR5 1 ;;
    BLT.S LR5 LR11 row ;;
    SET LR7 LR12 ; SET LR8 CR1 ;;
bottom:
    BGE.S LR8 {{ cr.ko }} bottom_tail ;;
    {{ border('LR7', full) }}
    INC LR7 1 ; INC LR8 1 ; B bottom ;;
bottom_tail:
    {{ border('LR7', tail) }}
    INC LR4 1 ;;
    BLT.S LR4 LR10 batch ;;
    HALT ;;
