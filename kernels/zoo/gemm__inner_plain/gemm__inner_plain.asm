{# Keep the K-contiguous input rows. Reduce each dot directly into its
   destination lane, assembling one packed output row in the accumulator. #}
{% set q = cr.qf_in0 ~ '.L' %}
{% set f = cr.full ~ '.L' %}
{% set blocks = (k + 127) // 128 %}
{% set slots = ['LR0', 'LR1', 'LR2', 'LR3'] %}
{% set pack = 128 %}
{% set preloaded = blocks <= 4 and (out0_d0 == 1 or blocks <= 2) %}
{% macro seed() %}
    MULT.EE LR13 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6
{%- endmacro %}
{% macro dot(slot, ds) %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR10 {{ ds }}.L
{%- endmacro %}
    SET LR0 CR0 ; SET LR6 CR0 ; SET LR4 CR0 ;;
    SET LR13 CR0 ; SET LR7 {{ cr.n }} ; DEC LR6 1 ;;
    INC LR13 128 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    INC LR1 128 ;;
    ADD LR2 LR1 LR1 ;;
{% if out0_d0 > 1 %}
    SET LR2 {{ cr.out0_d0 }} ;;
batch_outer:
    SET LR4 CR0 ; SET LR7 {{ cr.n }} ;;
{% else %}
    ADD LR3 LR2 LR1 ;;
{% endif %}
channel:
    LD.MULT R1 LR4 {{ cr.w }} ; SET LR8 {{ cr.out0_d1 }} ; SET LR11 {% if out0_d0 == 1 %}CR0{% else %}LR3{% endif %} ;;
{% if preloaded %}
{% for i in range(blocks) %}
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slots[i] }} ;;
{% endfor %}
{% endif %}
{% if out0_d0 == 1 and 2 <= blocks <= 4 %}
{# Pipeline across adjacent input rows as well as across K blocks. Stop
   prefetching at each packed-row boundary, including the tensor tail. #}
    SET LR9 CR0 ; SET LR5 CR0 ; SET LR14 CR0 ;;
    INC LR9 {{ pack }} ; DEC LR14 1 ;;
packed_group:
    {{ seed() }} ; SET LR12 LR8 ; SET LR10 LR14 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR8 LR9 packed_dot ;;
    SET LR12 LR9 ;;
packed_dot:
{% for i in range(blocks - 1) %}
    {{ dot(slots[i], cr.full) }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% if i == 0 %} ; INC LR10 1{% endif %}{% if i == blocks - 2 %} ; BEQ LR12 CR1 packed_last{% endif %} ;;
{% endfor %}
    {{ dot(slots[blocks - 1], cr.k_tail) }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; DEC LR12 1 ; DEC LR8 1 ; B packed_dot ;;
packed_last:
    {{ dot(slots[blocks - 1], cr.k_tail) }} ; INC LR5 1 ; DEC LR8 1 ; BEQ LR8 CR1 channel_end ;;
    INC LR6 1 ; {{ store(cr.group_ds) }} ; B packed_group ;;
{% else %}
group:
    SET LR12 CR0 ;;
    {{ seed() }} ; SET LR10 CR0 ; INC LR12 {{ pack }} ;;
item:
    SET LR5 LR11 ; SET LR9 CR1 ;;
batch:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if preloaded %}
{% for i in range(blocks) %}
    {{ dot(slots[i], cr.k_tail if i == blocks - 1 else cr.full) }}{% if i + 1 < blocks %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% else %}
    SET LR15 LR4 ; SET LR14 {{ cr.chunks }} ;;
    INC LR15 1 ; LD.MULT.CYCLIC LR15 {{ cr.w }} LR0 ; DEC LR14 1 ;;
k_block:
    {{ dot('LR0', cr.full) }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    INC LR15 1 ; LD.MULT.CYCLIC LR15 {{ cr.w }} LR0 ; DEC LR14 1 ; BNE LR14 CR1 k_block ;;
    {{ dot('LR0', cr.k_tail) }} ;;
{% endif %}
    INC LR10 1 ; DEC LR9 1 ; BEQ LR9 CR1 item_done ;;
{% if out0_d0 > 128 %}
    BNE LR10 LR1 next_batch ;;
    INC LR6 1 ; {{ store(cr.full) }} ;;
    {{ seed() }} ; SET LR10 CR0 ;;
next_batch:
{% endif %}
    ADD LR5 LR5 {{ cr.batch_step }} ; B batch ;;
item_done:
    ADD LR11 LR11 {{ cr.chunks }} ; DEC LR8 1 ; BEQ LR8 CR1 channel_end ;;
    DEC LR12 1 ; BNE LR12 CR1 item ;;
    INC LR6 1 ; {{ store(cr.group_ds) }} ; B group ;;
{% endif %}
channel_end:
    INC LR6 1 ; {{ store(cr.end_ds) }} ;;
{% if not preloaded %}
    SET LR4 LR15 ;;
{% endif %}
    INC LR4 1 ; DEC LR7 1 ; BNE LR7 CR1 channel ;;
{% if out0_d0 > 1 %}
    ADD LR3 LR3 {{ cr.batch_step }} ; DEC LR2 1 ; BNE LR2 CR1 batch_outer ;;
{% endif %}
    HALT ;;
