{% set blocks = (in0_d1 + 127) // 128 %}
{% set spatial = in0_d0 * in0_d2 * in0_d3 %}
{% macro product(ds) -%}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 {{ blocks }}
{%- endmacro %}
{% macro stream(ds, label) %}
    # Each scale row stays resident across all spatial positions of its block.
    SET LR1 LR3 ; SET LR2 LR3 ; SET LR4 CR0 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    DEC LR2 {{ blocks }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if spatial > 1 %}
{{ label }}:
    {{ product(ds) }} ; INC LR1 {{ blocks }} ; INC LR4 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR4 {{ cr.last_prefetch }} {{ label }} ;;
{% endif %}
    {{ product(ds) }} ;;
{% endmacro %}
{% if blocks == 2 and spatial > 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR1 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    SUB LR2 LR0 CR1 ; SET LR4 CR0 ; LD.MULT R1 LR3 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
paired_rows:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR4 {{ cr.last_prefetch }} paired_rows ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% elif blocks == 1 and spatial > 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SUB LR2 LR0 CR1 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
single_rows:
    {{ product(cr.tail) }} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR1 {{ cr.last_prefetch }} single_rows ;;
    {{ product(cr.tail) }} ;;
{% else %}
    SET LR0 CR0 ; SET LR3 CR0 ;;
{% if blocks > 1 %}
full_block:
    {{ stream(cr.full, 'full_rows') }}
    INC LR3 1 ; BLT.S LR3 {{ cr.last_full_block }} full_block ;;
{% endif %}
    {{ stream(cr.tail, 'tail_rows') }}
{% endif %}
    HALT ;;
