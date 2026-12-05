{# Gather each logical query vector from the producer's token-lane layout. #}
    SET LR0 CR0 ; SET LR11 CR0 ; SET LR15 CR0 ;;
    SET LR9 {{ cr.head_groups }}.H ;;
transpose_group:
    SET LR1 CR0 ; SET LR7 CR0 ; SET LR11 CR0 ;;
transpose_head:
    SET LR5 CR0 ; SET LR6 LR0 ;;
transpose_key:
    SET LR2 LR6 ; SET LR3 LR1 ; SET LR4 LR1 ;;
    SET LR10 {{ cr.mk }}.L ; SET LR8 CR0 ; SET LR12 CR0 ;;
    DEC LR8 1 ; INC LR12 128 ;;
transpose_piece:
    MULT.VE LR11 CR0 0 LR11 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
gather:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.EE LR3 CR1 0 LR11 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ds }}.H ; INC LR8 1 ; ADD LR4 LR4 {{ cr.head_groups }}.L ;;
    ADD LR3 LR3 {{ cr.head_groups }}.L ; DEC LR10 1 ;;
    BLT.S LR4 {{ cr.a_info }}.L same_head ;;
    SUB LR4 LR4 {{ cr.a_info }}.L ; SET LR3 CR0 ; ADD LR2 LR2 {{ cr.a_info }}.H ;;
    INC.MODP2 LR3 LR4 7 ; B store_piece ;;
same_head:
    BLT.S LR3 LR12 same_row ;;
    DEC LR3 128 ; INC LR2 1 ;;
    B store_piece ;;
same_row:
    BGT.S LR10 CR0 gather ;;
store_piece:
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in0 }}.L {{ cr.panel }} LR7 ;;
    INC LR7 1 ; BGT.S LR10 CR0 transpose_piece ;;
    INC LR5 1 ; INC LR6 {{ (in0_d2+127)//128 }} ; BLT.S LR5 {{ cr.mk }}.H transpose_key ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.head_groups }}.L transpose_head ;;
    B product_start ;;
{# Multiply one gathered query tile by each scalar RHS key. #}
product_start:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 LR15 ;;
    SET LR14 CR0 ; SET LR5 LR9 ; SET LR6 {{ cr.head_groups }}.H ;;
    SUB LR6 LR6 LR9 ;;
    BEQ LR6 CR0 product_group ;;
product_group_offset:
    ADD LR1 LR1 {{ cr.bgroup }} ; DEC LR6 1 ; BGT.S LR6 CR1 product_group_offset ;;
product_group:
    SET LR2 LR1 ; SET LR3 {{ cr.lane_info }}.H ; SET LR6 {{ cr.head_groups }}.L ;;
product_head:
    SET LR7 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
product_column:
    SET LR8 CR0 ;;
product_tile:
    SET LR10 LR0 ; ADD LR11 LR2 LR15 ; ADD LR12 LR3 LR13 ;;
{% set parts = out0_d1 %}
{% for _ in range(parts) %}    ADD LR10 LR10 LR8 ;;
{% endfor %}
    SET LR9 CR0 ;;
    DEC LR9 1 ;;
{% if m <= 128 and n == 64 and in1_d1 == 64 and k % 2 == 0 %}
{# Two consecutive keys share one physical RHS row. Keep both scalar
   indices ready and preserve the independently quantized query pieces. #}
    SET LR8 LR12 ;;
    INC LR8 64 ;;
{% macro pair_mac(first) %}
    LD.MULT R0 LR11 {{ cr.rhs }} ;;
{% for key in range(2) %}
    LD.MULT.CYCLIC LR10 {{ cr.panel }} LR14 {% if key == 0 %}; INC LR11 1{% endif %} ;;
{% for part in range(parts) %}
    MULT.RC.VE LR14 {{ 'LR12' if key == 0 else 'LR8' }} 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first and key == 0 and part == 0 else '' }} ; INC LR10 1 {% if not loop.last %}; LD.MULT.CYCLIC LR10 {{ cr.panel }} LR14{% elif key == 1 %}; INC LR9 2{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
    {{ pair_mac(true) }}
    BGE.S LR9 {{ cr.mk }}.H product_done ;;
product_pair:
    {{ pair_mac(false) }}
    {# The branch reads LR9 before any increments in its own word. #}
    BLT.S LR9 {{ cr.mk }}.H product_pair ;;
product_done:
    SET LR8 CR0 ;;
{% else %}
{% macro mac(first) %}
    LD.MULT R0 LR11 {{ cr.rhs }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.panel }} LR14 ;;
{% for part in range(parts) %}
    MULT.RC.VE LR14 LR12 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first and part == 0 else '' }} ; INC LR10 1 {% if loop.last %}; INC LR9 1{% else %}; LD.MULT.CYCLIC LR10 {{ cr.panel }} LR14{% endif %} ;;
{% endfor %}
{% if ((m+127)//128-1)*parts %}    INC LR10 {{ ((m+127)//128-1)*parts }} ;;{% endif %}
{% if in1_d1 >= 128 %}
    INC LR11 {{ (in1_d1+127)//128 }} ;;
{% else %}
    INC LR12 {{ in1_d1 }} ;;
    SUB LR12 LR12 LR13 ;;
    BLT.S LR12 {{ cr.lane_info }}.L no_wrap_{{ 'first' if first else 'loop' }} ;;
    SUB LR12 LR12 {{ cr.lane_info }}.L ;;
    INC LR11 1 ;;
no_wrap_{{ 'first' if first else 'loop' }}:
    ADD LR12 LR12 LR13 ;;
{% endif %}
{% endmacro %}
    {{ mac(true) }}
    BGE.S LR9 {{ cr.mk }}.H product_done ;;
product_key:
    {{ mac(false) }}
    BLT.S LR9 {{ cr.mk }}.H product_key ;;
product_done:
{% endif %}
    INC LR8 1 ;;
{% if m > 128 %}
    SET LR9 CR0 ;;
    INC LR9 {{ (m+127)//128 }} ;;
    BLT.S LR8 LR9 product_full ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_info }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR7 1 ; INC LR13 1 ;;
    SET LR9 CR0 ;;
    INC LR9 128 ;;
    BLT.S LR13 LR9 column_check ;;
    SET LR13 CR0 ; INC LR15 1 ;;
column_check:
    BLT.S LR7 {{ cr.out_info }}.H product_column ;;
    SET LR0 LR10 ; SET LR2 LR11 ; SET LR3 LR12 ;;
{% for _ in range(parts) %}    SUB LR0 LR0 LR8 ;;
{% endfor %}
{% if parts %}    INC LR0 {{ parts }} ;;{% endif %}
    DEC LR2 {{ (n-1)//128 }} ; DEC LR3 {{ (n-1)%128 }} ;;
    DEC LR6 1 ; BGT.S LR6 CR1 product_head ;;
    DEC LR5 1 ;;
    BEQ LR5 CR0 finished ;;
    SET LR15 LR4 ; SET LR0 CR0 ; SET LR9 LR5 ;;
    SET LR6 {{ cr.head_groups }}.H ;;
    SUB LR6 LR6 LR5 ;;
next_a_group:
    ADD LR0 LR0 {{ cr.agroup }} ; DEC LR6 1 ; BGT.S LR6 CR1 next_a_group ;;
    B transpose_group ;;
finished:
    HALT ;;
{% if m > 128 %}
product_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B product_tile ;;
{% endif %}
