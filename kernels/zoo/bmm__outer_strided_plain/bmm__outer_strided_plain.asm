{% if k < 16 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ; SET LR14 {{ cr.heads }}.H ;;
short_group:
    SET LR15 {{ cr.heads }}.L ;;
short_head:
    SET LR7 {{ cr.sizes }}.L ;;
short_tile:
    SET LR13 {{ cr.sizes }}.H ; SET LR9 LR5 ; SET LR2 CR0 ;;
short_column:
    SET LR8 LR4 ; SET LR11 LR9 ; SET LR10 CR0 ;;
    INC LR10 {{ k }} ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; LD.MULT R0 LR11 {{ cr.in1 }} ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR10 1 ;;
    BEQ LR10 CR0 short_store ;;
short_reduce:
    ADD LR8 LR8 {{ cr.strides }}.L ; ADD LR11 LR11 {{ cr.strides }}.H ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; LD.MULT R0 LR11 {{ cr.in1 }} ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR10 1 ; BNE LR10 CR0 short_reduce ;;
short_store:
    BEQ LR7 CR1 short_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; B short_stored ;;
short_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
short_stored:
    ADD LR6 LR6 {{ cr.sizes }}.L ; INC.MODP2 LR2 CR1 7 ; DEC LR13 1 ; BEQ LR13 CR0 short_columns_done ;;
    BNE LR2 CR0 short_column ; INC LR9 1 ; B short_column ;;
short_columns_done:
    ADD LR6 LR6 {{ cr.rewind }} ; INC LR4 1 ; DEC LR7 1 ; BNE LR7 CR0 short_tile ;;
    SUB LR4 LR4 {{ cr.sizes }}.L ; ADD LR4 LR4 {{ cr.headsteps }}.L ; ADD LR5 LR5 {{ cr.headsteps }}.H ; DEC LR15 1 ; BNE LR15 CR0 short_head ;;
    ADD LR4 LR4 {{ cr.agap }} ; ADD LR5 LR5 {{ cr.bgap }} ; DEC LR14 1 ; BNE LR14 CR0 short_group ;;
    HALT ;;
{% else %}
{# LR0..3 identify the four cyclic slots. A and B pointers always walk
   together, but B stays two loads ahead of its consumers in R0/R1. #}
{% macro load_a(slot, step) %}LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR{{ slot }} ; {{ step }} LR8 LR8 {{ cr.strides }}.L{% endmacro %}
{% macro load_b(slot, step) %}LD.MULT R{{ slot % 2 }} LR9 {{ cr.in1 }} ; {{ step }} LR9 LR9 {{ cr.strides }}.H{% endmacro %}
{% macro product(slot, first=false) %}MULT.RC.VE LR{{ slot }} LR{{ 10 + slot % 2 }} 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}{% endmacro %}

{% macro sweep(tag, half, slots, step, back, reverse) %}
{{ tag }}:
    # The first four A rows and the first two B rows are already resident.
    {{ product(slots[0], true) }} ; {{ load_b(slots[2], step) }} ; INC.MODP2 LR10 CR1 7 ; INC LR11 1 ;;
    {{ product(slots[1]) }} ; {{ load_b(slots[3], step) }} ; SET LR12 {{ cr.blocks }} ;;
    {{ product(slots[2]) }} ; {{ load_a(slots[0], step) }} ;;
    {{ product(slots[3]) }} ; {{ load_a(slots[1], step) }} ;;
{{ tag }}_middle:
    {{ load_a(slots[2], step) }} ;;
    {{ load_a(slots[3], step) }} ;;
    {{ load_b(slots[0], step) }} ;;
    {{ load_b(slots[1], step) }} ;;
    {{ product(slots[0]) }} ; {{ load_b(slots[2], step) }} ;;
    {{ product(slots[1]) }} ; {{ load_b(slots[3], step) }} ;;
    {{ product(slots[2]) }} ; {{ load_a(slots[0], step) }} ;;
    {{ product(slots[3]) }} ; {{ load_a(slots[1], step) }} ; DEC LR12 1 ; BGT.S LR12 CR1 {{ tag }}_middle ;;
    # Keep the last block in registers for the opposite-direction sweep.
    # Reverse the pointers to the first missing A and B rows of that sweep.
    {{ load_a(slots[2], step) }} ;;
    {{ load_a(slots[3], step) }} ;;
    {{ load_b(slots[0], step) }} ; {{ back }} LR8 LR8 {{ cr.strides }}.L ;;
    {{ load_b(slots[1], step) }} ; {{ back }} LR8 LR8 {{ cr.strides }}.L ;;
    {{ product(slots[0]) }} ; {{ load_b(slots[2], step) }} ; {{ back }} LR8 LR8 {{ cr.strides }}.L ;;
    {{ product(slots[1]) }} ; {{ load_b(slots[3], step) }} ; SET LR12 LR1 ;;
    {{ product(slots[2]) }} ; {{ back }} LR9 LR9 {{ cr.strides }}.H ; DEC LR13 1 ; DEC LR12 1 ;;
    {{ product(slots[3]) }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; ADD LR6 LR6 {{ cr.sizes }}.L ; BEQ LR13 CR0 {{ 'next_head' if half == 'H' else 'next_tile' }} ;;
{% if reverse %}
    BNE LR10 LR12 {{ reverse }} ;;
{% endif %}
{% endmacro %}

{% macro tile(tag, half) %}
{{ tag }}_tile:
    SET LR13 {{ cr.sizes }}.H ; SET LR9 LR5 ;;
    B {{ tag }}_preload ;;
{{ tag }}_chunk:
    SUB LR9 LR9 {{ cr.strides }}.H ;;
    INC LR9 1 ;;
{{ tag }}_preload:
    SUB LR8 LR4 {{ cr.strides }}.L ; SUB LR9 LR9 {{ cr.strides }}.H ; SUB LR10 LR1 CR1 ;;
    SET LR11 LR10 ;;
{% for slot in range(4) %}
    {{ load_a(slot, 'ADD') }} ;;
{% endfor %}
    {{ load_b(0, 'ADD') }} ;;
    {{ load_b(1, 'ADD') }} ;;
    {{ sweep(tag ~ '_forward', half, [0,1,2,3], 'ADD', 'SUB', false) }}
    {{ sweep(tag ~ '_reverse', half, [3,2,1,0], 'SUB', 'ADD', tag ~ '_forward') }}
    B {{ tag }}_chunk ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR14 {{ cr.heads }}.H ;;
    INC LR1 128 ; SUB LR6 LR6 {{ cr.sizes }}.L ;;
    ADD LR2 LR1 LR1 ;;
    ADD LR3 LR2 LR1 ;;
group:
    SET LR15 {{ cr.heads }}.L ;;
head:
    SET LR7 {{ cr.sizes }}.L ;;
select_tile:
    BEQ LR7 CR1 tail_tile ;;
    {{ tile('full', 'L') }}
next_tile:
    INC LR4 1 ; DEC LR7 1 ; ADD LR6 LR6 {{ cr.rewind }} ; B select_tile ;;
    {{ tile('tail', 'H') }}
next_head:
    INC LR6 1 ;;
    SUB LR6 LR6 {{ cr.sizes }}.L ; SUB LR4 LR4 {{ cr.sizes }}.L ;;
    INC LR4 1 ;;
    ADD LR4 LR4 {{ cr.headsteps }}.L ; ADD LR5 LR5 {{ cr.headsteps }}.H ; DEC LR15 1 ; BGT.S LR15 CR1 head ;;
    ADD LR4 LR4 {{ cr.agap }} ; ADD LR5 LR5 {{ cr.bgap }} ; DEC LR14 1 ; BGT.S LR14 CR1 group ;;
    HALT ;;
{% endif %}
