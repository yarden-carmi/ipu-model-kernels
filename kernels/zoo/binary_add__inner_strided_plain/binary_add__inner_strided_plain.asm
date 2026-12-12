{% set C = in0_d2 %}
{% set step = [128, 4 * out0_d1] | min %}
{% set first = [C, 128] | min // 8 %}
{% set second = (C - 128) // 8 if C > 128 else first %}
{# Each in1 row supplies one scalar to the current output row. Walk the
   four planes for each item, adding directly to the reshaped in0 lanes. #}
{% macro add_lane(delta, last=false) %}
    MULT.EE LR8 CR1 0 LR0 {{ cr.outmask }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR13 {{ cr.outmask }}.H ; INC LR13 1 ; ADD LR12 LR12 {{ delta }} ; LD.MULT R0 LR12 {{ cr.in1 }} {% if last %}; BLT.S LR13 LR14 add_item{% endif %} ;;
{% endmacro %}

    INC LR6 {{ first }} ; INC LR7 {{ second }} ; INC LR14 {{ step - 2 }} ;;
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ; SET LR15 {{ cr.counts }}.L ;;
out_row:
    SET LR4 {{ cr.seq_lo }} ; SET LR5 {{ cr.seq_hi }} ; INC LR11 {{ step // 8 }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
in0_chunk:
    MULT.VE LR0 CR1 0 LR0 {{ cr.outmask }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 0 ; DEC LR6 1 ; DEC LR11 1 ; BEQ LR6 {{ cr.counts }}.H in0_boundary ;;
    ADDBI LRD2 8 ; ADDBI LRD4 8 ; BNE LR11 CR0 in0_chunk ;;
    B add_start ;;
in0_boundary:
    SET LR12 CR0 ; SET LR6 LR7 ; INC LR1 1 ;;
    INC LR12 {{ first + second }} ; ADDBI LRD4 8 ;;
    SUB LR7 LR12 LR7 ;;
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ; BEQ LR11 CR0 add_start ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; B in0_chunk ;;
add_start:
    SET LR12 LR9 ; SUB LR13 LR0 {{ cr.counts }}.H ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
add_item:
    {{ add_lane(cr.plane) }}
    {{ add_lane(cr.plane) }}
    {{ add_lane(cr.plane) }}
    {{ add_lane(cr.rewind, true) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outmask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; SET LR9 LR12 ; DEC LR15 1 ; BEQ LR10 {{ cr.lastrow }} finish ;;
    INC LR10 1 ; BNE LR15 CR0 out_row ;;
    INC.MODP2 LR8 {{ cr.counts }}.H 7 ; SET LR15 {{ cr.counts }}.L ; SET LR9 CR0 ; BLT.S LR10 {{ cr.block_switch }} out_row ;;
    INC LR9 1 ; B out_row ;;
finish:
    HALT ;;
