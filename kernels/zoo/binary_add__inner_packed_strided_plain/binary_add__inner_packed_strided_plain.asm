// Walk the strided view as a logical flat index (row, lane).  Translate
// each logical input row into the producer's groups of 256 packed rows.
    INC LR13 128 ; SET LR14 CR0 ; SET LR3 CR0 ;;
batch:
    SET LR4 CR0 ; SET LR5 LR14 ; SET LR15 {{ cr.dims }}.H ;;
origin:
    BLT.S LR5 {{ cr.span }}.L row ;;
    SUB LR5 LR5 {{ cr.span }}.L ; INC LR4 1 ; B origin ;;
row:
    SET LR6 LR4 ; SET LR7 LR5 ; SET LR12 {{ cr.span }}.L ;;
    SET LR2 CR0 ;;
gather:
    BLT.S LR7 {{ cr.span }}.L locate ;;
    SUB LR7 LR7 {{ cr.span }}.L ; INC LR6 1 ;;
locate:
    SET LR11 LR6 ; SET LR10 CR0 ;;
{% if in0_d0 <= 32 %}
{% for i in range(in0_d0 - 1) %}
    BLT.S LR11 {{ cr.span }}.H group_init ;;
    SUB LR11 LR11 {{ cr.span }}.H ; ADD LR10 LR10 {{ cr.plane }} ;;
{% endfor %}
    NOP ;;
{% else %}
plane_loop:
    BLT.S LR11 {{ cr.span }}.H group_init ;;
    SUB LR11 LR11 {{ cr.span }}.H ; ADD LR10 LR10 {{ cr.plane }} ; B plane_loop ;;
{% endif %}
group_init:
    SET LR8 LR13 ;;
    ADD LR8 LR8 LR13 ;;
group_loop:
    BLT.S LR11 LR8 half_group ;;
    SUB LR11 LR11 LR8 ; ADD LR10 LR10 {{ cr.group }} ; B group_loop ;;
half_group:
    SET LR9 LR7 ;;
{% macro bit(p) %}
    SET LR8 CR0 ;;
    INC LR8 {{ p }} ;;
    BLT.S LR11 LR8 skip_{{ p }} ;;
    DEC LR11 {{ p }} ; INC LR10 {{ (p * in0_d2) // 128 }} ; INC LR9 {{ (p * in0_d2) % 128 }} ;;
skip_{{ p }}:
{% endmacro %}
{% for p in [128, 64, 32, 16, 8, 4, 2, 1] %}
    {{ bit(p) }}
{% endfor %}
    NOP ;;
address:
    BLT.S LR9 LR13 loaded ;;
    DEC LR9 128 ; INC LR10 1 ; B address ;;
loaded:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.masks }}.L ; ADD LR6 LR6 {{ cr.step_row }} ; ADD LR7 LR7 {{ cr.step_lane }} ; DEC LR12 1 ;;
    INC LR2 1 ;;
    BEQ LR12 CR0 final_chunk ;;
    BLT.S LR2 LR13 gather ;;
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; SET LR2 CR0 ; B gather ;;
final_chunk:
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; DEC LR15 1 ; ADD LR5 LR5 {{ cr.dims }}.L ;;
    BNE LR15 CR0 origin ;;
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.dims }}.L batch ;;
    HALT ;;
