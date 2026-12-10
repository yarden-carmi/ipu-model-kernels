{% set chunks = (s0_k + 127) // 128 %}
{% macro load_pair() %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
{% endmacro %}
    {{ load_pair() }}
{% for i in range(chunks) %}
    {% set half = 'H' if loop.last else 'L' %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if loop.first else '' }} LR0 {{ cr.widths }}.{{ half }} {% if loop.last %}; ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_scale }}.L {{ cr.dot }} LR0 {% else %}; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 {% endif %};;
    {% if not loop.last %}
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
    {% endif %}
{% endfor %}
    LD.MULT R0 LR0 {{ cr.dot }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.one }}.L {{ cr.qf_scale }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    HALT ;;
