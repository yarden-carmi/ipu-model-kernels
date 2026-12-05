{# Transpose four token rows at a time. Columns j, j+32, j+64 and j+96
   share a source lane; their physical row offsets differ by height/4. #}
{% macro pack(k) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 4 ; {% if k %}ADDBI LRD6 4 ;{% endif %} {% if k < 3 %}LD.MULT R0 LR12 {{ cr.in0 }} ; ADD LR12 LR12 {{ cr.quarter }}.L{% else %}ADD LR1 LR1 {{ cr.raw_step }}.L ; ADD LR2 LR2 {{ cr.raw_step }}.H{% endif %} ;;
{% endmacro %}
{% macro emit(r) %}
    SET LR5 {{ cr.stride4_lo }} ; SET LR7 {{ cr.spaced_dst }} ; SET LR3 CR0 ; LD.MULT R0 LR3 {{ cr.tile }} ;;
{% if r %}
    ADDBI LRD4 {{ r }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 4 ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.tile }} ;;
emit{{ r }}:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 4 ; ADDBI LRD6 1 ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.tile }} ; BLT.S LR3 LR15 emit{{ r }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 4 ; ADDBI LRD6 1 ; LD.MULT R0 LR12 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
    ADD LR12 LR12 {{ cr.width_mask }}.L ;;
{% endmacro %}

    BGT.S {{ cr.qf_out0 }}.L {{ cr.qf_in0 }}.L direct ; SET LR8 CR0 ;;
    INC LR10 128 ; INC LR15 31 ; SET LR14 {{ cr.width_mask }}.L ;;
tile_rows:
    SET LR1 LR8 ; SET LR2 LR9 ;;
tile_chunk:
    SET LR3 CR0 ;;
pack_group:
    SET LR5 {{ cr.consecutive }} ; SET LR7 {{ cr.consecutive }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    ADDB LRD4 LR2 ; SET LR12 LR1 ;;
{% for k in range(4) %}
    {{ pack(k) }}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.width_mask }}.H {{ cr.qf_in0 }}.L {{ cr.tile }} LR3 ; BLT.S LR2 LR10 no_carry ;;
    INC LR1 1 ; DEC LR2 128 ;;
no_carry:
    INC LR3 1 ; BLT.S LR3 LR15 pack_group ;;
    ADD LR1 LR1 {{ cr.quarter }}.L ; SET LR12 LR11 ; DEC LR15 1 ;;
    ADD LR1 LR1 {{ cr.quarter }}.L ;;
    ADD LR1 LR1 {{ cr.quarter }}.L ;;
{% for r in range(4) %}
    {{ emit(r) }}
{% endfor %}
    INC LR11 1 ; INC LR15 1 ;;
    BLT.S LR11 LR14 tile_chunk ;;
    ADD LR11 LR11 {{ cr.width_mask }}.L ;;
    ADD LR11 LR11 {{ cr.width_mask }}.L ;;
    ADD LR11 LR11 {{ cr.width_mask }}.L ;;
    ADD LR14 LR11 {{ cr.width_mask }}.L ; INC LR9 4 ; BGE.S LR11 LR13 finish ;;
    BLT.S LR9 LR10 tile_rows ;;
    SET LR9 CR0 ; INC LR8 1 ; B tile_rows ;;
finish:
    HALT ;;

{# For a wider-exponent output, cancellation can expose input bits lost
   by requantizing the tile. Gather those calls directly into the FP32 ACC. #}
{% macro gather(lane='LR2') %}
    MULT.EE {{ lane }} CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.quarter }}.H ;
{% endmacro %}
{% macro first_three(tail) %}
    {{ gather() }} INC.MODP2 LR3 LR15 7 ; ADD LR12 LR1 {{ cr.quarter }}.L ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    {{ gather() }} INC LR3 32 ; ADD LR12 LR12 {{ cr.quarter }}.L ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    {{ gather() }} INC LR3 32 ; ADD LR12 LR12 {{ cr.quarter }}.L ; LD.MULT R0 LR12 {{ cr.in0 }} {% if not tail %}; SET LR10 LR2 ; BLT.S LR2 LR7 direct_no_carry{% endif %} ;;
{% endmacro %}
direct:
    INC LR7 128 ; INC LR15 33 ;;
    SUB LR7 LR7 {{ cr.raw_step }}.H ; SET LR11 {{ cr.quarter }}.L ;;
    ADD LR11 LR11 LR11 ; SET LR8 {{ cr.raw_step }}.L ;;
    INC LR8 1 ; DEC LR4 1 ; DEC LR13 1 ;;
    ADD LR11 LR11 LR11 ;;
direct_rows:
    SET LR5 LR14 ; ADD LR9 LR4 {{ cr.width_mask }}.L ;;
direct_chunk:
    SET LR2 LR6 ; SET LR1 LR5 ; SET LR3 CR15.H ;;
    INC LR3 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
direct_group:
    {{ first_three(false) }}
    {{ gather('LR10') }} INC LR3 32 ; ADD LR1 LR1 LR8 ; SUB LR2 LR2 LR7 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 CR15.H direct_group ;;
    B direct_tail ;;
direct_no_carry:
    {{ gather('LR10') }} INC LR3 32 ; ADD LR1 LR1 {{ cr.raw_step }}.L ; ADD LR2 LR2 {{ cr.raw_step }}.H ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 CR15.H direct_group ;;
direct_tail:
    {{ first_three(true) }}
    {{ gather() }} INC LR3 32 ; ADD LR12 LR4 CR1 ; LD.MULT R0 LR12 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; ADD LR5 LR5 LR11 ; SET LR10 CR1 ;;
    BLT.S LR4 LR9 direct_chunk ;;
    INC.MODP2 LR6 LR10 7 ; BGE.S LR4 LR13 direct_done ;;
    BNZ LR6 direct_rows ;;
    INC LR14 1 ; B direct_rows ;;
direct_done:
    HALT ;;
