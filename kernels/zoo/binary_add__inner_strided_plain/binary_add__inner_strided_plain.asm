{% macro add_packed(label, mask) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 LR2 ;;
    BEQ LR8 CR0 batch_done_{{ label }} ;;
batch_step_{{ label }}:
{% set batchstride = (in1_d1 * in1_d2 + 127) // 128 %}
{% for i in range((batchstride + 254) // 255) %}
    INC LR6 {{ [255, batchstride - i * 255] | min }} ;;
{% endfor %}
    DEC LR8 1 ;;
    BNE LR8 CR0 batch_step_{{ label }} ;;
batch_done_{{ label }}:
    SET LR8 LR3 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
    BEQ LR8 CR0 row_done_{{ label }} ;;
row_step_{{ label }}:
{% if in1_d2 // 128 %}
{% for i in range(((in1_d2 // 128) + 254) // 255) %}
    INC LR6 {{ [255, in1_d2 // 128 - i * 255] | min }} ;;
{% endfor %}
{% endif %}
{% if in1_d2 % 128 %}
    INC LR7 {{ in1_d2 % 128 }} ;;
    BLT.S LR7 LR9 row_no_carry_{{ label }} ;;
    DEC LR7 128 ; INC LR6 1 ;;
row_no_carry_{{ label }}:
{% endif %}
    DEC LR8 1 ;;
    BNE LR8 CR0 row_step_{{ label }} ;;
row_done_{{ label }}:
    SET LR12 LR15 ;;
    DEC LR12 1 ;;
chunk_step_{{ label }}:
    BLT.S LR12 LR9 chunk_done_{{ label }} ;;
    DEC LR12 128 ; INC LR6 1 ; B chunk_step_{{ label }} ;;
chunk_done_{{ label }}:
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; SET LR12 LR6 ;;
    INC LR12 1 ;;
    BGE.S LR6 {{ cr.packed_last }} no_next_{{ label }} ;;
    LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR9 ;;
no_next_{{ label }}:
    MULT.RC.VE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
outer:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 LR2 ;;
row:
    SET LR10 LR4 ; SET LR11 LR5 ; SET LR15 CR0 ;;
block:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR14 CR0 ;;
element:
    SET LR12 LR10 ; SET LR13 LR11 ;;
{% if in0_d2 <= 4096 %}
{% for _ in range((in0_d2 - 1) // 128) %}
    BLT.S LR13 {{ cr.lanes }} load ;;
    SUB LR13 LR13 {{ cr.lanes }} ; INC LR12 1 ;;
{% endfor %}
{% else %}
lane_reduce:
    BLT.S LR13 {{ cr.lanes }} load ;;
    SUB LR13 LR13 {{ cr.lanes }} ; INC LR12 1 ; B lane_reduce ;;
{% endif %}
load:
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.EE LR13 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD6 7 ; INC LR14 1 ; INC LR15 1 ;;
    ADDBI LRD6 1 ; INC LR10 {{ ((in0_d0 * in0_d1) // in0_d2) * ((in0_d2 + 127) // 128) }} ; INC LR11 {{ (in0_d0 * in0_d1) % in0_d2 }} ; BLT.S LR11 {{ cr.wrap_threshold }} nowrap ;;
    SUB LR11 LR11 {{ cr.dim2 }} ; INC LR10 {{ (in0_d2 + 127) // 128 }} ;;
nowrap:
    BGE.S LR15 {{ cr.dim2 }} store_tail ;;
    BLT.S LR14 {{ cr.lanes }} element ;;
    {{ add_packed('full', 'CR15.L') }}
    INC LR1 1 ; B block ;;
store_tail:
    {{ add_packed('tail', cr.tail ~ '.L') }}
    INC LR1 1 ;;
    INC LR3 1 ; INC LR5 {{ in0_d0 }} ;;
    BLT.S LR5 {{ cr.dim2 }} base_ok ;;
    SUB LR5 LR5 {{ cr.dim2 }} ; INC LR4 {{ (in0_d2 + 127) // 128 }} ;;
base_ok:
    BLT.S LR3 {{ cr.dim1 }} row ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.dim0 }} outer ;;
    HALT ;;
