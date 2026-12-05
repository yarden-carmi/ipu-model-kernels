{% macro pair(edge) %}
    SET LR4 LR1 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR10 CR0 ;;
    INC LR6 64 ;;
channel_{{ 'edge' if edge else 'inner' }}:
    SET LR7 LR4 ;;
{% for row in range(3) %}
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR8 LR3 ;;
{% for p in range(2) %}
{% for t in range(3) %}
    MULT.EE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if row == 0 and t == 0 else '' }} {{ 'LR5' if p == 0 else 'LR6' }} {{ cr.one }}.L {% if t > 0 and not (edge and p == 0 and t == 1) %}; INC LR8 1 {% endif %};;
{% endfor %}
{% endfor %}
{% if row == 0 %}
    BEQ LR11 CR0 top_{{ 'edge' if edge else 'inner' }} ;;
    INC LR7 1 ;;
top_{{ 'edge' if edge else 'inner' }}:
{% elif row == 1 %}
    INC LR7 1 ;;
{% endif %}
{% endfor %}
    INC LR4 {{ in0_d2 }} ; INC LR5 1 ; INC LR6 1 ;;
    INC LR10 1 ; BLT.S LR10 LR13 channel_{{ 'edge' if edge else 'inner' }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR0 ;;
    INC LR13 63 ;;
row:
    SET LR3 CR0 ;;
    {{ pair(true) }}
    SET LR3 CR0 ; SET LR12 CR0 ;;
    INC LR3 3 ; INC LR12 1 ;;
column:
    {{ pair(false) }}
    INC LR3 4 ; INC LR12 1 ;;
    SET LR9 CR0 ;;
    INC LR9 {{ out0_d3 // 2 }} ;;
    BLT.S LR12 LR9 column ;;
    INC LR1 1 ;;
    BEQ LR11 CR0 first_row ;;
    INC LR1 1 ;;
first_row:
    INC LR11 1 ;;
    SET LR9 CR0 ;;
    INC LR9 {{ out0_d2 }} ;;
    BLT.S LR11 LR9 row ;;
    HALT ;;
