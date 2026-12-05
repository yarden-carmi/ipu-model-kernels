{# The winner packs nine spatial items per group, even when a group spans
   multiple physical rows. Walk those rows directly; no input staging. #}
{% set group_rows = (9 * out0_d3 + 127) // 128 %}
{% set last_rows = (((out0_d2 - 1) % 9 + 1) * out0_d3 + 127) // 128 %}
{% macro mac(scalar, first=false) %}
MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro taps(count, label, looped=false) %}
{# R0 and R1 hold the coarse and residual digits for the same taps. #}
    LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ; SUB LR1 LR0 CR1 ; SET LR2 LR14 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% for j in range(count) %}
    {{ mac('LR1') }} ; INC LR1 1 {% if loop.first %}; LD.MULT R1 LR3 {{ cr.w }} ; INC LR3 1 ; ADD LR6 LR6 {{ cr.planes }}{% endif %} ;;
    {{ mac('LR2') }} ; INC LR2 1 {% if not loop.first and (not loop.last or looped) %}; ADD LR6 LR6 {{ cr.planes }}{% endif %}{% if not loop.last %}; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0{% elif looped %}; DEC LR4 1 ; BNE LR4 CR1 {{ label }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR9 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ;;
    INC LR14 127 ; DEC LR5 1 ;;
batch:
    SET LR8 {{ cr.channels }} ; SUB LR7 LR0 CR1 ;;
channel:
    SET LR9 LR13 ; SET LR10 LR12 ;;
group:
    SET LR11 CR0 ;;
    INC LR11 {{ group_rows }} ;;
{% if last_rows != group_rows %}
    BNE LR10 CR1 row ;;
    DEC LR11 {{ group_rows - last_rows }} ;;
{% endif %}
row:
    SET LR3 LR7 ; SET LR6 LR9 ; SET LR4 {{ cr.blocks }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ; INC LR3 1 ;;
    {{ mac('CR1', true) }} ; LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ; INC LR3 1 ;;
    {{ mac('CR1') }} ;;
{% if k > 32 %}
block:
    {{ taps(32, 'block', true) }}
{% endif %}
    {{ taps((k - 1) % 32 + 1, 'last') }}
    BNE LR11 CR1 full_row ;;
    BEQ LR10 CR1 tail_row ;;
    {{ store(cr.group_end) }}
    DEC LR10 1 ; B group ;;
full_row:
    {{ store(cr.full) }}
    DEC LR11 1 ; B row ;;
tail_row:
    {{ store(cr.tail) }}
{% if last_rows != group_rows %}
{% for _ in range(group_rows - last_rows) %}
    ACTIVATE.QUANTIZE identity {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endfor %}
{% endif %}
    ADD LR7 LR7 {{ cr.wstride }} ; DEC LR8 1 ; BNE LR8 CR1 channel ;;
    ADD LR13 LR13 {{ cr.batch_stride }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
