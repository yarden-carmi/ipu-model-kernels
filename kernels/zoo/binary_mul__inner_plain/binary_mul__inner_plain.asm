{% macro row(ds, next=false, branch='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if next %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }} {% endif %} ;;
    {% if next %}LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 {{ branch }} ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if out0_d0 * out0_d1 > 1 %}
group:
{% if (out0_d2 + 127) // 128 > 32 %}
    SET LR2 CR0 ;;
group_chunks:
    {{ row(cr.full, true, '; INC LR2 1 ; BLT.S LR2 ' ~ cr.chunk_end ~ ' group_chunks') }}
    {{ row(cr.tail, true, '; BLT.S LR1 ' ~ cr.last ~ ' group') }}
{% else %}
{% for chunk in range((out0_d2 + 127) // 128) %}{{ row(cr.tail if loop.last else cr.full, true, ('; BLT.S LR1 ' ~ cr.last ~ ' group') if loop.last else '') }}{% endfor %}
{% endif %}
{% endif %}
{% if (out0_d2 + 127) // 128 > 32 %}
    SET LR2 CR0 ;;
final_chunks:
    {{ row(cr.full, true, '; INC LR2 1 ; BLT.S LR2 ' ~ cr.chunk_end ~ ' final_chunks') }}
    {{ row(cr.tail) }}
{% else %}
{% for chunk in range((out0_d2 + 127) // 128) %}{{ row(cr.tail if loop.last else cr.full, not loop.last) }}{% endfor %}
{% endif %}
    HALT ;;
