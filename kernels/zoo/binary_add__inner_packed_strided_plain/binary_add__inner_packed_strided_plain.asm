{% set d = out0_d2 %}
// Same gather, with a general row/lane carry for the view stride.
{% set padded_in = in0_d0 > 1 and (in0_d1 * in0_d2) % 128 != 0 %}
{% macro load_input(tag) %}
{% if padded_in %}
    SET LR12 LR3 ; SET LR0 LR9 ; SET LR7 CR0 ;;
locate_{{ tag }}:
    BLT.S LR12 {{ cr.chunk }} input_{{ tag }} ;;
    BNE LR12 {{ cr.chunk }} cross_{{ tag }} ;;
    BLT.S LR0 {{ cr.lane_step }}.H input_{{ tag }} ;;
cross_{{ tag }}:
    SUB LR12 LR12 {{ cr.chunk }} ; SUB LR0 LR0 {{ cr.lane_step }}.H ; ADD LR7 LR7 {{ cr.chunk }} ;;
    INC LR7 1 ;;
    BGE.S LR0 CR0 locate_{{ tag }} ;;
    INC LR0 128 ; DEC LR12 1 ; B locate_{{ tag }} ;;
input_{{ tag }}:
    ADD LR12 LR12 LR7 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
{% else %}
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% endif %}
{% endmacro %}
{% macro scalar_add() %}
    MULT.EE {{ 'LR0' if padded_in else 'LR12' }} CR1 0 {{ 'LR7' if padded_in else 'LR0' }} CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L
{% endmacro %}
// In1 columns are paired. Each pass visits one slot of each pair,
// adding the selected lane to every other output lane in place.
{% macro add_slot(tag, slot, n) %}
    SET LR7 LR11 ; SET LR12 LR1 ; SET LR2 LR6 ;;
{% if slot %}
    ADD LR7 LR7 {{ lr.out0_d1 }} ;;
{% endif %}
column_group_{{ tag }}:
    BEQ LR2 CR0 lane_group_{{ tag }} ;;
    ADD LR12 LR12 {{ cr.in1_steps }}.H ; DEC LR2 1 ; B column_group_{{ tag }} ;;
lane_group_{{ tag }}:
    BLT.S LR7 LR13 add_start_{{ tag }} ;;
    DEC LR7 128 ; INC LR12 1 ; B lane_group_{{ tag }} ;;
add_start_{{ tag }}:
    SET LR2 CR0 ; SET LR0 CR0 ; LD.MULT R0 LR12 {{ cr.in1 }} ;;
    DEC LR2 {{ 2-slot }} ; SET LR13 CR0 ;;
    INC LR13 {{ n//2-2 }} ;;
add_lane_{{ tag }}:
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; INC LR2 2 ; ADD LR12 LR12 {{ cr.in1_steps }}.L ; DEC LR13 1 ; LD.MULT R0 LR12 {{ cr.in1 }} ; BLT.S LR0 LR13 add_lane_{{ tag }} ;;
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; INC LR2 2 ; INC LR13 129 ;;
{% endmacro %}
    INC LR13 128 ; DEC LR5 1 ;;
batch:
    SET LR8 LR10 ; SET LR4 CR0 ; SET LR11 CR0 ;;
item:
    SET LR3 LR4 ; SET LR9 LR8 ; SET LR6 CR0 ;;
{% macro general(tag, n, mask) %}
    SET LR2 CR0 {% if not padded_in %}; SET LR12 LR9{% endif %} ;;
    DEC LR2 1 ;;
    {{ load_input(tag ~ '_first') }}
{% if padded_in %}
    SET LR7 CR0 ;;
{% endif %}
gather_{{ tag }}:
{% if padded_in %}
    {{ scalar_add() }} ; INC LR2 1 ; BEQ LR2 {{ cr.tail if n != 128 else cr.scalar }}.H add_{{ tag }} ;;
    ADD LR3 LR3 {{ cr.step }}.L ; ADD LR9 LR9 {{ cr.lane_step }}.L ; BLT.S LR9 {{ cr.step }}.H load_{{ tag }} ;;
    DEC LR9 128 ; INC LR3 1 ;;
load_{{ tag }}:
    {{ load_input(tag ~ '_next') }}
    SET LR7 CR0 ; B gather_{{ tag }} ;;
{% elif out0_d0 * out0_d1 % 128 %}
    // Choose the carry before the multiply, then load its successor in
    // the same word. LR12 snapshots the lane before the pointer advances.
    INC LR2 1 ; BLT.S LR9 {{ cr.step }}.H no_carry_{{ tag }} ;;
    {{ scalar_add() }} ; SET LR12 LR9 ; SUB LR9 LR9 {{ cr.step }}.H ; ADD LR3 LR3 {{ cr.lane_step }}.H ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR2 {{ cr.tail if n != 128 else cr.scalar }}.H gather_{{ tag }} ;;
last_{{ tag }}:
    {{ scalar_add() }} ; SET LR12 LR9 ; INC LR2 1 ; B add_{{ tag }} ;;
no_carry_{{ tag }}:
    {{ scalar_add() }} ; SET LR12 LR9 ; ADD LR9 LR9 {{ cr.lane_step }}.L ; ADD LR3 LR3 {{ cr.step }}.L ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR2 {{ cr.tail if n != 128 else cr.scalar }}.H gather_{{ tag }} ;;
    B last_{{ tag }} ;;
{% else %}
    {{ scalar_add() }} ; INC LR2 1 ; ADD LR3 LR3 {{ cr.step }}.L ; ADD LR9 LR9 {{ cr.lane_step }}.L ; BLT.S LR9 {{ cr.step }}.H load_{{ tag }} ;;
    DEC LR9 128 ; INC LR3 1 ;;
load_{{ tag }}:
    LD.MULT R0 LR3 {{ cr.in0 }} ; SET LR12 LR9 ; BLT.S LR2 {{ cr.tail if n != 128 else cr.scalar }}.H gather_{{ tag }} ;;
    {{ scalar_add() }} ; INC LR2 1 ;;
{% endif %}
add_{{ tag }}:
    {{ add_slot(tag ~ '_even', 0, n) }}
    {{ add_slot(tag ~ '_odd', 1, n) }}
    INC LR5 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
{% if d > 128 %}
full_chunk:
    {{ general('full', 128, 'CR15.L') }}
    ADD LR3 LR3 {{ cr.step }}.L ; ADD LR9 LR9 {{ cr.lane_step }}.L ; INC LR6 1 ; BLT.S LR9 {{ cr.step }}.H next_chunk ;;
    DEC LR9 128 ; INC LR3 1 ;;
next_chunk:
    SET LR7 CR0 ;;
    INC LR7 {{ (d-1)//128 }} ;;
    BLT.S LR6 LR7 full_chunk ;;
{% endif %}
    {{ general('tail', (d-1)%128+1, cr.tail ~ '.L') }}
    INC LR8 {{ out0_d0 }} ; INC LR11 1 ;;
    BLT.S LR8 LR13 item_next ;;
    DEC LR8 128 ; INC LR4 1 ;;
item_next:
    BLT.S LR11 {{ lr.out0_d1 }} item ;;
    INC LR10 1 ; ADD LR1 LR1 {{ cr.in1_batch }} ;;
    BLT.S LR10 LR14 batch ;;
    HALT ;;
