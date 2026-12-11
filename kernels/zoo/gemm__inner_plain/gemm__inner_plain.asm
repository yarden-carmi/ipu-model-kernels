{% set ds = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro weights() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac() %}MULT.RC.VE LR0 LR3 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; {{ weights() }} ; INC LR3 1{% endmacro %}
{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; SET LR12 LR5 ; INC LR5 1{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.s0_m }} ; DEC LR11 1 ; DEC LR8 1 ;;
row:
    SET LR4 LR11 ; SET LR6 {{ cr.tiles }} ; DEC LR10 1 ;;
    {{ weights() }} ;;
tile:
    # The last MAC of the preceding tile already fetched this tile's bias.
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; {{ weights() }} ; SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;;
{% if s0_k // 128 %}
{% if s0_k % 128 %}
    DEC LR9 1 ;;
{% endif %}
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 LR11 ; DEC LR9 1 ;;
{% for group in range(4) %}
{% for i in range(32) %}
    {{ mac() }}{% if group == 3 and i == 31 %} ; BNE LR9 CR0 chunk{% endif %} ;;
{% endfor %}
{% endfor %}
{% endif %}
{% if s0_k % 128 %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 LR11 ;;
{% for group in range(4) %}
{% for i in range(32) %}
{% if group * 32 + i < s0_k % 128 %}
    {{ mac() }} ;;
{% endif %}
{% endfor %}
{% endfor %}
{% endif %}
    LD.MULT R0 LR5 {{ cr.in1 }} ; DEC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT R0 LR5 {{ cr.addend }} ;;
{% if s0_n % 128 == 0 %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_addend }}.L ; ACC.ADD ; {{ store(ds) }} ; BNE LR6 CR0 tile ;;
    SET LR8 LR2 ; BNE LR10 CR0 row ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_addend }}.L ; ACC.ADD ; BEQ LR6 CR0 final_tile ;;
    {{ store(ds) }} ; B tile ;;
final_tile:
    {{ store(cr.tail ~ '.L') }} ; SET LR8 LR2 ; BNE LR10 CR0 row ;;
{% endif %}
    HALT ;;
