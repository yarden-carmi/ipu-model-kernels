{# Each channel owns packed spatial rows. The coefficient vector is loaded
   once per 128 channels and addressed elementwise as in the starting kernel. #}
{% macro row(mask, next) %}
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 {% if next %}; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
block:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
channel:
    SET LR6 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% if (in0_d3 + 8) // 9 > 1 %}
group:
    {% for j in range((in0_d2 * 9 + 127) // 128) %}
    {{ row(cr.group_tail if j == (in0_d2 * 9 + 127) // 128 - 1 else cr.full, true) }}
    {% endfor %}
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.groups_before_last }} group ;;
{% endif %}
    {% set last_chunks = (in0_d2 * ((in0_d3 - 1) % 9 + 1) + 127) // 128 %}
    {% for j in range((in0_d2 * 9 + 127) // 128) %}
    {{ row(cr.zero if j >= last_chunks else (cr.last_tail if j == last_chunks - 1 else cr.full), j != (in0_d2 * 9 + 127) // 128 - 1) }}
    {% endfor %}
    INC LR2 1 ; INC LR3 1 ;;
    BEQ LR3 {{ cr.inner }} done ;;
    BLT.S LR2 {{ cr.lanes }} channel ;;
    SET LR2 CR0 ; INC LR1 1 ; B block ;;
done:
    HALT ;;
