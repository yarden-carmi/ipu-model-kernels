{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro mac() %}MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD{% endmacro %}
{% macro loadw() %}INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endmacro %}
{% macro chunk(label, count, last) %}
{{ label }}:
{% if count > 1 %}
    {{ mac() }} ; INC LR3 1 ; {{ loadw() }} ; BLT.S LR3 {{ cr.last_lane if last else cr.full_lane }} {{ label }} ;;
{% endif %}
    {{ mac() }} ; INC LR3 1 {% if last %}; LD.MULT R0 LR5 {{ cr.in1 }}{% else %}; INC LR2 1 ; {{ loadw() }} ; B chunk_select{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR7 {{ cr.chunks }} ; {{ loadw() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; {{ loadw() }} ;;
chunk_select:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 LR9 {% if s0_k > 128 %}; DEC LR7 1 ; BEQ LR7 CR1 final_mac{% endif %} ;;
{% if s0_k > 128 %}
{{ chunk('full_mac', 128, false) }}
{% endif %}
{{ chunk('final_mac', (s0_k - 1) % 128 + 1, true) }}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in1 }}.L ; ACC.ADD ; DEC LR6 1 ;;
{% if s0_n % 128 and s0_n > 128 %}
    BEQ LR6 CR0 tail_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B tile ;;
tail_store:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% if not s0_n % 128 and s0_n > 128 %}
    BNE LR6 CR0 tile ;;
{% endif %}
    ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
