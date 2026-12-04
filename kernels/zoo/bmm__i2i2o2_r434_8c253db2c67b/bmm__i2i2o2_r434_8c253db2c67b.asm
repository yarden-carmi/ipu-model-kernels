{# Each A row contains one M tile for one reduction index. B stays in
   its producer layout: the scalar cursor crosses interleaved heads. #}
{% macro step(first, again='') %}
    LD.MULT R0 LR9 {{ cr.in1 }} ; DEC LR14 1 ;;
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR15 ; ADD LR9 LR9 {{ cr.bc }} ;;
    MULT.RC.VE LR15 LR5 0 LR15 {{ cr.store_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; ADD LR11 LR11 {{ cr.ac }}{% if again %} ; BNE LR14 CR0 {{ again }}{% endif %} ;;
{% endmacro %}

{% macro store(half) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.store_ds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0
{%- endmacro %}

    BNE {{ cr.k_mode }}.H CR0 pack ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SET LR15 CR0 ;;
group:
    SET LR2 LR1 ; SET LR5 CR0 ; SET LR4 LR6 ;;
head:
    SET LR8 {{ cr.n_heads }}.L ;;
column:
    SET LR12 LR10 ; SET LR13 {{ cr.oc }} ;;
tile:
    SET LR11 LR12 ; SET LR9 LR2 ; SET LR14 {{ cr.k_mode }}.L ;;
    {{ step(true) }}
    BEQ LR14 CR0 store ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    BEQ LR14 CR1 drain ;;
reduce:
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR15 ; ADD LR9 LR9 {{ cr.bc }} ; DEC LR14 1 ;;
    MULT.RC.VE LR15 LR5 0 LR15 {{ cr.store_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR11 LR11 {{ cr.ac }} ; BGT.S LR14 CR1 reduce ;;
drain:
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR15 ;;
    MULT.RC.VE LR15 LR5 0 LR15 {{ cr.store_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
store:
    DEC LR13 1 ;;
    BEQ LR13 CR0 tail ;;
    {{ store('L') }} ; INC LR12 1 ;;
    BNE LR13 CR0 tile ; INC LR0 1 ;;
tail:
    {{ store('H') }} ; INC.MODP2 LR5 CR1 7 ; DEC LR8 1 ;;
    BNE LR5 CR0 same_row ; INC LR0 1 ;;
    INC LR2 1 ;;
same_row:
    BNE LR8 CR0 column ;;
    ADD LR10 LR10 {{ cr.a_head }} ; DEC LR4 1 ;;
    BNE LR4 CR0 head ;;
    ADD LR1 LR1 LR7 ; DEC LR3 1 ;;
    BNE LR3 CR0 group ;;
    HALT ;;

{# Pack eight adjacent columns at a time. In each 32-K block, put
   even and odd K in separate rows to avoid mixing alternating scales.
   Keep both rows resident and consume them in the original MAC order. #}
{% macro gather(parity) %}
    SET LR12 LR0 ; SET LR13 LR1 ; ADD LR11 LR6 {{ 'CR0' if parity == 0 else cr.bc }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR15 ;;
{% for i in range(16) %}
    MULT.RC.VE LR15 CR1 0 LR15 {{ cr.store_ds }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD8 LRD12 0
    {%- if i > 0 %} ; ADDBI LRD12 8{% endif %}
    {%- if i < 15 %} ; LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR15 ; ADD LR11 LR11 LR7
    {%- else %} ; ACTIVATE.QUANTIZE identity {{ cr.store_ds }}.L {{ cr.qf_in1 }}.L {{ cr.packed_b }} LR2 ; INC LR2 1{% endif %} ;;
{% endfor %}
{% endmacro %}

pack:
    SUB LR2 LR15 CR1 ; SET LR5 CR0 ;;
    SET LR7 {{ cr.bc }} ;;
    ADD LR7 LR7 {{ cr.bc }} ;;
{# Create the byte lists [0,1,2,3] and [4,5,6,7]. #}
    SET LR0 CR0 ; SET LR1 CR0 ;;
{% for i in range(3,-1,-1) %}
    {% if i != 3 %}
        {% for bit in range(8) %}
    ADD LR0 LR0 LR0 ; ADD LR1 LR1 LR1 ;;
        {% endfor %}
    {% endif %}
    {% if i != 0 %}
    INC LR0 {{ i }} ; INC LR1 {{ i+4 }} ;;
    {% else %}
    INC LR1 4 ;;
    {% endif %}
{% endfor %}
pack_row:
    SET LR8 LR0 ; SET LR9 LR1 ; SET LR4 CR0 ;;
    INC LR4 16 ;;
pack_columns:
    SET LR6 LR5 ; SET LR14 {{ cr.k_mode }}.L ;;
pack_chunk:
    {{ gather(0) }}
    {{ gather(1) }}
    ADD LR6 LR11 {{ cr.bc }} ; DEC LR14 32 ;;
    BNE LR14 CR0 pack_chunk ;;
    ADDBI LRD8 8 ; DEC LR4 1 ;;
    BNE LR4 CR0 pack_columns ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.bc }} pack_row ;;

    SUB LR0 LR15 CR1 ; SET LR10 CR0 ;;
fast_group:
    SUB LR2 LR15 CR1 ; SET LR5 CR0 ; SET LR4 {{ cr.n_heads }}.H ;;
fast_head:
    SET LR8 {{ cr.n_heads }}.L ;;
fast_column:
    SET LR12 LR10 ; SET LR13 {{ cr.oc }} ;;
fast_tile:
    SUB LR11 LR12 {{ cr.ac }} ; SET LR9 LR2 ; SET LR1 {{ cr.k_mode }}.L ;;
    MULT.RC.VE LR15 CR0 0 LR15 {{ cr.store_ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
fast_chunk:
    LD.MULT R0 LR9 {{ cr.packed_b }} ; INC LR9 1 ; SET LR14 LR5 ;;
    LD.MULT R1 LR9 {{ cr.packed_b }} ; INC LR9 1 ; SET LR6 LR5 ;;
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR15 ; ADD LR11 LR11 {{ cr.ac }} ; INC LR6 128 ; DEC LR1 32 ;;
{% for i in range(32) %}
    {% set scalar = 'LR14' if i % 2 == 0 else 'LR6' %}
    MULT.RC.VE LR15 {{ scalar }} 0 LR15 {{ cr.store_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD
    {%- if i >= 2 %} ; INC {{ scalar }} 8{% endif %}
    {%- if i < 31 %} ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR15 ; ADD LR11 LR11 {{ cr.ac }}
    {%- else %} ; BNE LR1 CR0 fast_chunk{% endif %} ;;
{% endfor %}
    DEC LR13 1 ;;
    BEQ LR13 CR0 fast_tail ;;
    {{ store('L') }} ; INC LR12 1 ; INC LR0 1 ; B fast_tile ;;
fast_tail:
    {{ store('H') }} ; INC LR0 1 ; INC.MODP2 LR5 CR1 3 ; DEC LR8 1 ;;
    BNE LR5 CR0 fast_same_block ;;
    SET LR2 LR9 ;;
fast_same_block:
    BNE LR8 CR0 fast_column ;;
    ADD LR10 LR10 {{ cr.a_head }} ; DEC LR4 1 ;;
    BNE LR4 CR0 fast_head ;;
    DEC LR3 1 ;;
    BNE LR3 CR0 fast_group ;;
    HALT ;;
