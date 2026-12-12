{# The other view is a flat-storage traversal with d0 fastest. Map each
   flat index back through the stored shape, then through its packed layout. #}
{% macro increase(reg, n) %}
{% if n %}
{% if n < 256 %}
    INC {{ reg }} {{ n }} ;;
{% else %}
    SET LR4 CR0 ;;
{% for bit in range(24, -1, -1) if n >= 2 ** bit %}
{% if n >= 2 ** (bit + 1) %}
    ADD LR4 LR4 LR4 ;;
{% if (n // (2 ** bit)) % 2 %}
    INC LR4 1 ;;
{% endif %}
{% else %}
    INC LR4 1 ;;
{% endif %}
{% endfor %}
    ADD {{ reg }} {{ reg }} LR4 ;;
{% endif %}
{% endif %}
{% endmacro %}
{% macro peel_batch() %}
    BLT.S LR8 {{ cr.in0_d1 }} packed_group ;;
    SUB LR8 LR8 {{ cr.in0_d1 }} ; INC LR7 1 ;;
{% endmacro %}
{% set a = in0_d0 %}
{% set b = in0_d1 %}
{% set c = in0_d2 %}
    SET LR1 CR0 ; SET LR11 CR0 ; SET LR15 CR0 ;;
    INC LR0 128 ;;
batch:
    SET LR3 LR11 ; SET LR12 CR0 ;;
    {{ increase('LR12', b) }}
row:
    SET LR8 LR3 ; SET LR5 CR0 ; SET LR10 CR0 ;;
initial_plane:
    BLT.S LR8 {{ cr.in0_d2 }} initial_remainder ;;
    SUB LR8 LR8 {{ cr.in0_d2 }} ; INC LR5 1 ; BEQ LR15 CR0 initial_plane ;;
initial_remainder:
    BEQ LR8 CR0 channel_init ;;
initial_row_offset:
    DEC LR8 1 ; ADD LR10 LR10 {{ cr.rows_per_plane }} ; BLT.S CR1 LR8 initial_row_offset ;;
channel_init:
    SET LR9 {{ cr.in0_d2 }} ;;
chunk:
    SET LR2 CR0 ; LD.MULT R1 LR1 {{ cr.in1 }} ;;
gather:
    SET LR8 LR5 ; SET LR7 CR0 ; SET LR6 LR10 ;;
{% if a == 1 %}
{% elif a <= 32 %}
{% for x in range(a - 1) %}
    {{ peel_batch() }}
{% endfor %}
{% else %}
stored_batch:
    BLT.S LR8 {{ cr.in0_d1 }} packed_group ;;
    SUB LR8 LR8 {{ cr.in0_d1 }} ; INC LR7 1 ; BEQ LR15 CR0 stored_batch ;;
{% endif %}
{% if a > 1 %}
packed_group:
{% endif %}
{% if b > 64 %}
    SET LR4 CR0 ;;
    INC LR4 64 ;;
group_loop:
    BLT.S LR8 LR4 packed_lane ;;
    DEC LR8 64 ; INC LR6 {{ (a + 1) // 2 }} ; BEQ LR15 CR0 group_loop ;;
{% endif %}
{% if b > 64 %}
packed_lane:
{% endif %}
{% if a in [1, 2, 4, 8, 16, 32, 64, 128, 256, 512, 1024] %}
{% for bit in range(10) if a > 2 ** bit %}
    ADD LR8 LR8 LR8 ;;
{% endfor %}
    ADD LR7 LR7 LR8 ;;
{% else %}
    BEQ LR8 CR0 lane_carry ;;
slot_loop:
    DEC LR8 1 ; ADD LR7 LR7 LR13 ; BLT.S CR1 LR8 slot_loop ;;
lane_carry:
{% endif %}
lane_loop:
    BLT.S LR7 LR0 read_scalar ;;
    DEC LR7 128 ; INC LR6 1 ; BEQ LR15 CR0 lane_loop ;;
read_scalar:
    LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR10 LR10 {{ cr.row_step }} ;;
    MULT.EE LR7 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; DEC LR9 1 ;;
    {{ increase('LR5', (a * b) // c) }}
    INC LR2 1 ; BLT.S LR10 {{ cr.wrap_rows }} chunk_check ;;
    SUB LR10 LR10 {{ cr.wrap_rows }} ; INC LR5 1 ;;
chunk_check:
    BEQ LR9 CR0 tail ;;
    BLT.S LR2 LR0 gather ;;
    MULT.VE LR0 CR1 0 LR15 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BEQ LR15 CR0 chunk ;;
tail:
    MULT.VE LR0 CR1 0 LR15 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; DEC LR12 1 ;;
    INC LR1 1 ; ADD LR3 LR3 LR13 ; BLT.S CR0 LR12 row ;;
    INC LR11 1 ;;
    BLT.S LR11 LR14 batch ;;
    HALT ;;
