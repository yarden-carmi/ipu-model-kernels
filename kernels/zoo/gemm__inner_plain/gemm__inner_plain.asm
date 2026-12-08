{% set f = cr.tail ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set packing = out0_d3 <= 16 %}
{% macro bias_pair() %}
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; INC LR7 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; INC LR7 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ;;
{% endmacro %}
{% macro block(tag, count) %}
    LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ; SET LR3 CR0 ;;
    LD.MULT R1 LR7 {{ cr.w }} ; INC LR7 1 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; INC LR5 127 ; DEC LR3 1 ;;
{% if count > 1 %}
    INC LR8 {{ count - 2 }} ;;
{{ tag }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; BLT.S LR3 LR8 {{ tag }} ;;
{% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR5 1 ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ 'identity' if packing else act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.stage if packing else cr.out0 }} LR10 ; INC LR10 1 ;;
{% endmacro %}
{% macro pack_rows(count) %}
    LD.MULT R0 LR10 {{ cr.stage }} ; INC LR10 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ f }} {{ qo }} ; ACC.ADD.FIRST ;;
{% for slot in range(count) %}
    SET LR4 {{ cr.seq_lo }} ; SET LR5 {{ cr.seq_hi }} ; SET LR6 {{ cr.seq_lo }} ;;
    SET LR7 {{ cr.seq_hi }} ;;
{% for offset in range(0, out0_d3, 8) %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qo }} ; ACC.RESHAPE LRD4 LRD6 0{% if offset %} ; ADDBI LRD4 8 ; ADDBI LRD6 8{% elif slot %} ; ADDBI LRD6 {{ slot * out0_d3 }}{% endif %}{% if loop.last and slot + 1 < count %} ; LD.MULT R0 LR10 {{ cr.stage }} ; INC LR10 1{% endif %} ;;
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_ds }}.{{ 'L' if count == 4 else 'H' }} {{ qo }} {{ cr.out0 }} LR14 ; INC LR14 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    DEC LR10 1 ; SUB LR14 LR14 {{ cr.pitch }} ;;
batch:
    SET LR6 {{ cr.channels }} ; SET LR15 CR0 ;;
    DEC LR15 1 ;;
channel:
    SET LR13 CR0{% if out0_d3 > 128 %} ; SET LR2 LR11{% endif %} ;;
tile:
    SET LR7 LR15 ; ADD LR4 LR14 LR13 ;;
    {{ bias_pair() }}
{% if k > 128 %}
    SET LR9 LR12 ;;
blocks:
    {{ block('mac_full', 128) }}
    DEC LR9 1 ; BNE LR9 CR1 blocks ;;
{% endif %}
    {{ block('mac_tail', (k - 1) % 128 + 1) }}
{% if out0_d3 > 128 and out0_d3 % 128 != 0 %}
    BNE LR2 CR1 store_full ;;
    {{ store(cr.tail ~ '.L') }}
    B stored ;;
store_full:
    {{ store(f) }}
stored:
    DEC LR2 1 ; BNE LR2 CR1 next_tile ;;
    SET LR2 LR11 ;;
next_tile:
{% else %}
    {{ store(cr.tail ~ '.L') }}
{% endif %}
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.pitch }} tile ;;
    ADD LR15 LR15 {{ cr.weight_step }} ; DEC LR6 1 ; BNE LR6 CR1 channel ;;
    ADD LR14 LR14 {{ cr.batch }} ; DEC LR1 1 ; BNE LR1 CR1 batch ;;
{% if packing %}
    SET LR10 CR0 ; SET LR14 CR0 ;;
    DEC LR10 1 ; DEC LR14 1 ;;
pack_plane:
{% if out0_d2 >= 4 %}
    SET LR9 LR11 ;;
pack_group:
    {{ pack_rows(4) }}
    DEC LR9 1 ; BNE LR9 CR1 pack_group ;;
{% endif %}
{% if out0_d2 % 4 %}
    {{ pack_rows(out0_d2 % 4) }}
{% endif %}
    DEC LR2 1 ; BNE LR2 CR1 pack_plane ;;
{% endif %}
    HALT ;;
