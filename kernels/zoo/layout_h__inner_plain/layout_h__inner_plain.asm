# Transpose a height tile through up to sixteen width-major microtiles.
# Each scratch row contains eight width positions at a lane stride of eight.
{% macro gather_step() %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_rows }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 LR14
{% endmacro %}
{% macro unpack(h) %}
    SET LR13 CR0 ; LD.MULT R0 LR0 {{ cr.microtile }} ; SET LR4 {{ cr.consecutive }} ; SET LR5 {{ cr.consecutive }} ;;
    ADDBI LRD4 4 ; SET LR14 {{ cr.spaced }} ; SET LR15 {{ cr.spaced }} ;;
    SET LR4 {{ cr.consecutive }} ; ADDBI LRD14 32 ;;
    SET LR14 {{ cr.spaced }} ;;
{% if h %}
    ADDBI LRD14 {{ h }} ;;
{% endif %}
    {{ unpack_step(false) }} ; BEQ LR13 LR6 2f ;;
1:
    {{ unpack_step(true) }} ; BNE LR13 LR6 1b ;;
2:
    BEQ LR9 CR0 3f ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_rows }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; BEQ CR0 CR0 4f ;;
3:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_rows }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
4:
    ADD LR8 LR8 {{ cr.grid }}.H ;;
{% endmacro %}

{% macro unpack_step(advance) %}
    INC.MODP2 LR13 CR1 4 ; LD.MULT R0 LR13 {{ cr.microtile }} ;
{% if advance %} ADDBI LRD4 8 ; {% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_rows }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD14 LRD4 0
{% endmacro %}

    SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 {{ cr.consecutive }} ;;
    SET LR8 CR0 ; SET LR12 {{ cr.channels }} ;;
channel:
    SET LR7 {{ cr.grid }}.L ;;
height:
    SET LR1 LR10 ; SET LR2 LR11 ; SET LR3 LR11 ;;
    SET LR9 {{ cr.width_grid }}.L ; SET LR14 CR0 ;;
    INC LR14 8 ;;
    SUB LR14 LR14 {{ cr.tile_info }}.L ;;
    BNE LR14 CR0 chunk ;;
    ADDBI LRD2 4 ;;
    SET LR2 LR11 ;;
chunk:
    SET LR6 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ; INC LR14 8 ;;
    SUB LR14 LR14 {{ cr.tile_info }}.L ;;
pack:
    SET LR15 CR0 ; SET LR4 {{ cr.consecutive }} ; SET LR5 {{ cr.consecutive }} ; BNE LR14 CR0 1f ;;
    ADDBI LRD4 4 ;;
    SET LR4 {{ cr.consecutive }} ;;
1:
    INC LR15 8 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    BGE.S LR9 LR15 2f ;;
    SET LR15 LR9 ;;
2:
    SUB LR9 LR9 LR15 ; BEQ LR15 CR1 pack_last ;;
gather:
    {{ gather_step() }} ; ADD LR1 LR1 {{ cr.stride }}.L ; DEC LR15 1 ; BGE.S LR2 {{ cr.carry_at }} carry ;;
    ADDB LRD2 {{ cr.stride }}.H ; ADDBI LRD4 8 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BNE LR15 CR1 gather ;;
    BEQ CR0 CR0 pack_last ;;
carry:
    INC LR1 1 ; ADDB LRD2 {{ cr.tile_info }}.H ; ADDBI LRD4 8 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BNE LR15 CR1 gather ;;
pack_last:
    {{ gather_step() }} ; ACTIVATE.QUANTIZE identity {{ cr.ds_rows }}.L {{ cr.qf_in0 }}.L {{ cr.microtile }} LR6 ; BEQ LR9 CR0 final_pack ;;
    ADD LR1 LR1 {{ cr.stride }}.L ; INC LR6 1 ; DEC LR13 8 ; BGE.S LR2 {{ cr.carry_at }} carry_pack ;;
    ADDB LRD2 {{ cr.stride }}.H ; BNE LR13 CR0 pack ;;
    BEQ CR0 CR0 unpack ;;
carry_pack:
    INC LR1 1 ; ADDB LRD2 {{ cr.tile_info }}.H ; BNE LR13 CR0 pack ;;
    BEQ CR0 CR0 unpack ;;
final_pack:
    INC LR6 1 ;;
unpack:
    DEC LR6 1 ;;
{% for h in range(4) %}
    {{ unpack(h) }}
{% endfor %}
    SET LR14 CR0 ;;
    INC LR14 8 ;;
    SUB LR14 LR14 {{ cr.tile_info }}.L ;;
    BNE LR14 CR0 end_unpack ;;
{% for h in range(4, 8) %}
    {{ unpack(h) }}
{% endfor %}
end_unpack:
    BEQ LR9 CR0 end_height ;;
    SUB LR8 LR8 {{ cr.width_grid }}.H ; BEQ CR0 CR0 chunk ;;
end_height:
    SUB LR8 LR8 {{ cr.grid }}.H ; DEC LR7 1 ; BEQ LR7 CR1 end_channel ;;
    INC LR8 1 ; SET LR14 CR0 ; SET LR15 LR11 ;;
    ADDB LRD14 {{ cr.tile_info }}.L ;;
    SET LR11 LR15 ; BGE.S LR15 CR0 height ;;
    ADDBI LRD14 -128 ; INC LR10 1 ;;
    SET LR11 LR15 ; BEQ CR0 CR0 height ;;
end_channel:
    INC LR8 1 ; DEC LR12 1 ; BEQ LR12 CR1 done ;;
    ADDB LRD2 {{ cr.tile_info }}.L ; SET LR10 LR1 ;;
    SET LR11 LR2 ; BGE.S LR2 CR0 channel ;;
    ADDBI LRD2 -128 ; INC LR10 1 ;;
    SET LR11 LR2 ; BEQ CR0 CR0 channel ;;
done:
    HALT ;;
