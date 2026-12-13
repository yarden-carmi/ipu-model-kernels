{% macro row(mask) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% macro fast_row(mask, more) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if more %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
{% endmacro %}
{% if out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) <= 32 %}
    SET LR0 CR0 ; SET LR1 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% set chunks = (out0_d2 + 127) // 128 %}
{% set total = out0_d0 * out0_d1 * chunks %}
{% for i in range(total) %}
    {{ fast_row(cr.tail ~ '.L' if i % chunks == chunks - 1 else cr.full ~ '.L', not loop.last) }}
{% endfor %}
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
outer:
{% if (out0_d2 + 127) // 128 <= 32 %}
{% for i in range((out0_d2 + 127) // 128 - 1) %}
    {{ row(cr.full ~ '.L') }}
{% endfor %}
{% else %}
    SET LR3 {{ cr.blocks }} ; DEC LR3 1 ;;
chunks:
    {{ row(cr.full ~ '.L') }}
    DEC LR3 1 ; BNE LR3 CR0 chunks ;;
{% endif %}
    {{ row(cr.tail ~ '.L') }}
    BLT.S LR1 {{ cr.rows }} outer ;;
    HALT ;;
{% endif %}
