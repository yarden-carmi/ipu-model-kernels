{# The other view is a flat-storage traversal with d0 fastest. Map each
   flat index back through the stored shape, then through its packed layout.
   A tile can have different view and storage dimensions: output dimensions
   give the view strides, while input dimensions decode the flat index.
   LR5 tracks the quotient by stored d2; LR10 and LR4 track the remainder
   as a packed pair's row base and the lane offset of its slot. #}
{% macro increase(reg, n) %}
{% if n %}
{% if n < 256 %}
    INC {{ reg }} {{ n }} ;;
{% else %}
    SET LR8 CR0 ;;
{% for bit in range(24, -1, -1) if n >= 2 ** bit %}
{% if n >= 2 ** (bit + 1) %}
    ADD LR8 LR8 LR8 ;;
{% if (n // (2 ** bit)) % 2 %}
    INC LR8 1 ;;
{% endif %}
{% else %}
    INC LR8 1 ;;
{% endif %}
{% endfor %}
    ADD {{ reg }} {{ reg }} LR8 ;;
{% endif %}
{% endif %}
{% endmacro %}
{% macro peel_batch() %}
    BLT.S LR8 {{ cr.in0_d1 }} packed_group ;;
    SUB LR8 LR8 {{ cr.in0_d1 }} ; ADD LR6 LR6 {{ cr.batch_rows }} ;;
{% endmacro %}
{% set a = in0_d0 %}
{% set b = in0_d1 %}
{% set c = in0_d2 %}
{% set view_step = out0_d0 * out0_d1 %}
{% set step = view_step % c %}
    SET LR1 CR0 ; SET LR11 CR0 ; SET LR0 CR0 ;;
    INC LR0 128 ;;
batch:
    SET LR3 LR11 ; SET LR12 CR0 ;;
    {{ increase('LR12', out0_d1) }}
row:
    SET LR8 LR3 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    SET LR4 CR0 ;;
initial_plane:
    BLT.S LR8 {{ cr.in0_d2 }} initial_remainder ;;
    SUB LR8 LR8 {{ cr.in0_d2 }} ; INC LR5 1 ; BEQ CR0 CR0 initial_plane ;;
initial_remainder:
    BLT.S LR8 CR1 channel_init ;;
    BEQ LR8 CR1 initial_slot ;;
    DEC LR8 2 ; ADD LR10 LR10 LR15 ; BEQ CR0 CR0 initial_remainder ;;
initial_slot:
    SET LR4 {{ cr.in0_d1 }} ;;
channel_init:
    SET LR9 LR14 ;;
chunk:
    SET LR2 CR0 ; LD.MULT R1 LR1 {{ cr.in1 }} ;;
gather:
    SET LR8 LR5 ; SET LR6 LR10 ;;
{% if a == 1 %}
{% elif a <= 32 %}
{% for x in range(a - 1) %}
    {{ peel_batch() }}
{% endfor %}
{% else %}
stored_batch:
    BLT.S LR8 {{ cr.in0_d1 }} packed_group ;;
    SUB LR8 LR8 {{ cr.in0_d1 }} ; ADD LR6 LR6 {{ cr.batch_rows }} ; BEQ CR0 CR0 stored_batch ;;
{% endif %}
{% if a > 1 %}
packed_group:
{% endif %}
    ADD LR7 LR4 LR8 ; SET LR8 CR0 ;;
{% if b > 64 %}
lane_loop:
    BLT.S LR7 LR0 read_scalar ;;
    DEC LR7 128 ; INC LR6 1 ; BEQ CR0 CR0 lane_loop ;;
read_scalar:
{% endif %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR10 LR10 {{ cr.row_step }} ;;
    MULT.EE LR7 CR1 0 LR8 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; DEC LR9 1 ;;
    {{ increase('LR5', view_step // c) }}
{% if step % 2 %}
    BEQ LR4 CR0 advance_to_odd ;;
    SET LR4 CR0 ; ADD LR10 LR10 LR15 ; BEQ CR0 CR0 channel_wrap ;;
advance_to_odd:
    SET LR4 {{ cr.in0_d1 }} ;;
channel_wrap:
{% endif %}
    INC LR2 1 ; SET LR8 CR0 ; BLT.S LR10 {{ cr.wrap_rows }} chunk_check ;;
{% if c % 2 %}
    BNE LR10 {{ cr.wrap_rows }} wrap_odd ;;
    BEQ LR4 CR0 chunk_check ;;
wrap_odd:
    BNE LR4 CR0 wrap_to_even ;;
    SUB LR10 LR10 LR15 ; SET LR4 {{ cr.in0_d1 }} ; BEQ CR0 CR0 wrap_channel ;;
wrap_to_even:
    SET LR4 CR0 ;;
wrap_channel:
{% endif %}
    SUB LR10 LR10 {{ cr.wrap_rows }} ; INC LR5 1 ;;
chunk_check:
    BEQ LR9 CR0 tail ;;
    BLT.S LR2 LR0 gather ;;
    MULT.VE LR0 CR1 0 LR8 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BEQ CR0 CR0 chunk ;;
tail:
    MULT.VE LR0 CR1 0 LR8 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; DEC LR12 1 ;;
    INC LR1 1 ; ADD LR3 LR3 LR13 ; BLT.S CR0 LR12 row ;;
    INC LR11 1 ;;
    BLT.S LR11 LR13 batch ;;
    HALT ;;
