{% if k >= 128 and k <= 512 and k % 128 == 0 and in0_d2 >= 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro gather(step, next) %}
    MULT.VE LR4 CR1 0 LR4 {{ ds }} {{ q }} ; ACC.RESHAPE LRD0 LRD2 7{% if step %} ; ADDBI LRD2 1{% endif %}{% if next %} ; ADD LR12 LR12 {{ cr.stride }} ; LD.MULT R0 LR12 {{ cr.in0 }}{% endif %}
{%- endmacro %}
{% macro dot() %}
    LD.MULT R0 LR14 {{ cr.w }} ; INC LR14 1 ; SET LR6 CR0 ;;
    MULT.VE LR4 CR1 0 LR4 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; INC LR14 1 ; LD.MULT R0 LR14 {{ cr.w }} ; DEC LR6 1 ;;
feature:
{% for slot in ['LR4', 'LR12', 'LR13', 'LR15'][:k // 128] %}
    MULT.RC.VV {{ slot }} R0 0 LR4 {{ ds }} {{ q }} ; AGG.SUM LR6 {{ ds }} ; LD.MULT R0 LR14 {{ cr.w }} ; INC LR14 1 {% if loop.first %}; INC LR6 1 {% endif %}{% if loop.last %}; BLT.S LR6 LR2 feature {% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro store(ds_out) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds_out }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR14 1
{% endmacro %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    DEC LR5 1 ;;
batch:
    SET LR8 LR11 ; SET LR10 {{ cr.batchrows }} ; SET LR9 CR0 ;;
    SET LR0 CR0 ; SET LR1 CR0 ;;
row:
    SET LR12 LR8 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
gather_chunk:
    LD.MULT R0 LR12 {{ cr.in0 }} ; SET LR2 CR0 ; SET LR3 CR0 ; SET LR14 LR15 ;;
    {{ gather(false, true) }} ; DEC LR14 2 ;;
gather_middle:
    {{ gather(true, true) }} ; DEC LR14 1 ; BNE LR14 CR1 gather_middle ;;
    {{ gather(true, false) }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.gathered }} LR4 ;;
    LD.MULT.CYCLIC LR4 {{ cr.gathered }} LR13 ; ADD LR12 LR12 {{ cr.stride }} ;;
    INC LR13 128 ;;
{% if k > 128 %}
    {# Compare against the end index, formed by repeated doubling/addition. #}
    SET LR6 LR15 ;;
{% for j in range(k // 128 - 1) %}
    ADD LR6 LR6 LR15 ;;
{% endfor %}
    BNE LR13 LR6 gather_chunk ;;
{% endif %}
    SET LR12 LR15 ; ADD LR13 LR15 LR15 ; SET LR14 CR0 ;;
    ADD LR15 LR13 LR15 ; SET LR3 {{ cr.tiles }} ; DEC LR14 1 ;;
tile:
    SET LR2 {{ cr.lanes }} ;;
    DEC LR2 {{ 2 if k == 128 else 1 }} ;;
    {{ dot() }}
    DEC LR3 1 ; BEQ LR3 CR1 last_tile ;;
    {{ store(cr.full) }} ; B tile ;;
last_tile:
    {{ store(cr.tail) }} ;;
    ADDBI LRD0 1 ; INC LR9 1 ; DEC LR10 1 ;;
    BNE LR9 {{ cr.lanes }} next_row ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    INC LR8 1 ;;
next_row:
    BNE LR10 CR0 row ;;
    ADD LR11 LR11 {{ cr.batchstep }} ; DEC LR7 1 ;;
    BNE LR7 CR0 batch ;;
    HALT ;;
{% else %}
{% macro mac(last) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; ADD LR2 LR2 {{ cr.stride }} {% if last %}; DEC LR1 1 ; BNE LR1 CR1 inner{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR14 CR0 ; SET LR5 CR0 ;;
    SET LR11 LR7 ;;
batch:
    SET LR8 LR14 ; SET LR9 CR0 ; SET LR10 {{ cr.batchrows }} ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR8 ; SET LR1 {{ cr.kblocks }} ;;
inner:
{% for i in range(32) %}{{ mac(i == 31) }}{% endfor %}
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR9 1 ; DEC LR10 1 ;;
    INC LR5 1 ; BNE LR9 {{ cr.lanes }} next_row ;;
    SET LR9 CR0 ; INC LR8 1 ;;
next_row:
    BNE LR10 CR0 row ;;
    ADD LR14 LR14 {{ cr.batchstep }} ; DEC LR11 1 ;;
    BNE LR11 CR0 batch ;;
    HALT ;;
{% endif %}
