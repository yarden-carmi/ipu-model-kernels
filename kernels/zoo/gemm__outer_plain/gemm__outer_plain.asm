{% set ds = cr.store_ds ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% set pack = in0_d1 % 128 != 0 %}

{# One channel tile is accumulated across the M lanes. Advance the input
   row in the same word that consumes the preceding cyclic load. #}
{% macro mac(next=false) %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR7 1{% if next %} ; ADD LR5 LR5 {{ cr.pitch }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0{% endif %}
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.in0_d0 }} ;;
    SET LR9 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    DEC LR9 1 ; DEC LR14 1 ; INC LR15 124 ;;
gemm_batch:
    SET LR3 {{ cr.n }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
gemm_channel:
    SET LR4 LR1 ; SET LR13 {{ cr.pitch }} ;;
gemm_tile:
    LD.MULT R0 LR10 {{ cr.b }} ; SET LR5 LR4 ; SET LR6 LR11 ; SET LR8 {{ cr.chunks }}.L ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
{% if k > 128 %}
gemm_chunk:
    BEQ LR8 CR1 gemm_final ;;
    LD.MULT R0 LR6 {{ cr.w }} ; SET LR7 LR14 ;;
gemm_full_mac:
    {{ mac(true) }} ; BLT.S LR7 LR15 gemm_full_mac ;;
    {{ mac(true) }} ; INC LR6 1 ;;
    {{ mac(true) }} ; DEC LR8 1 ; B gemm_chunk ;;
{% endif %}
gemm_final:
    LD.MULT R0 LR6 {{ cr.w }} ; SET LR7 LR14 ; SET LR12 {{ cr.chunks }}.H ;;
{% set last = (k - 1) % 128 + 1 %}
{% if last <= 32 %}
    {% for i in range(last - 1) %}{{ mac(true) }} ;;
    {% endfor %}
{% else %}
gemm_final_mac:
    {{ mac(true) }} ; BLT.S LR7 LR12 gemm_final_mac ;;
    {{ mac(true) }} ;;
{% endif %}
    {{ mac() }} ; INC LR9 1 ; ACTIVATE.QUANTIZE {{ 'identity' if pack else act }} {{ ds }} {{ qo }} {{ cr.stripes if pack else cr.out0 }} LR9 ;;
    INC LR4 1 ; DEC LR13 1 ; BNE LR13 CR1 gemm_tile ;;
    INC LR10 1 ; ADD LR11 LR6 CR1 ; DEC LR3 1 ; BNE LR3 CR1 gemm_channel ;;
    ADD LR1 LR5 CR1 ; DEC LR2 1 ; BNE LR2 CR1 gemm_batch ;;

{% if pack %}
{# Compact the stripe tails. Each reshape is bounded by both the source
   stripe and the destination row, so no padding is read or propagated. #}
{% macro indexes(pair, cursor, shift) %}
    SET LR{{ pair }} {{ cr.seq_lo }} ; SET LR{{ pair + 1 }} {{ cr.seq_hi }} ; ADD {{ shift }} {{ cursor }} LR12 ;;
    DEC {{ shift }} 8 ;;
    ADDB LRD{{ pair }} {{ shift }} ;;
{% endmacro %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR3 1 ; SET LR5 {{ cr.in0_d0 }} ; SET LR11 CR0 ;;
    INC LR11 128 ;;
pack_batch:
    SET LR6 {{ cr.n }} ; SET LR9 CR0 ;;
pack_channel:
    SET LR7 {{ cr.pitch }} ;;
pack_stripe:
    INC LR3 1 ; LD.MULT R0 LR3 {{ cr.stripes }} ; SET LR8 CR0 ; SET LR10 LR11 ; BEQ LR7 CR1 pack_tail_stripe ;;
    B pack_segment ;;
pack_tail_stripe:
    SET LR10 CR0 ;;
    INC LR10 {{ in0_d1 % 128 }} ;;
pack_segment:
    SUB LR12 LR10 LR8 ; SUB LR13 LR11 LR9 ;;
    BLE.S LR12 LR13 pack_cap ;;
    SET LR12 LR13 ;;
pack_cap:
    SET LR13 CR0 ;;
    INC LR13 8 ;;
    BLE.S LR12 LR13 pack_indexes ;;
    SET LR12 LR13 ;;
pack_indexes:
    {{ indexes(14, 'LR8', 'LR13') }}
    {{ indexes(0, 'LR9', 'LR13') }}
    SET LR13 CR0 ;;
    INC LR13 8 ;;
    SUB LR13 LR13 LR12 ;;
    MULT.VE LR2 CR1 0 LR2 {{ ds }} {{ qo }} ; ACC.RESHAPE LRD14 LRD0 LR13 ; ADD LR8 LR8 LR12 ; ADD LR9 LR9 LR12 ;;
    BNE LR9 LR11 pack_check_source ;;
    ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR4 ; SET LR9 CR0 ;;
    INC LR4 1 ;;
pack_check_source:
    BLT.S LR8 LR10 pack_segment ;;
    DEC LR7 1 ; BNE LR7 CR1 pack_stripe ;;
    DEC LR6 1 ; BNE LR6 CR1 pack_channel ;;
{% if (out0_d1 * out0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{ act }} {{ cr.store_ds }}.H {{ qo }} {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
{% endif %}
    DEC LR5 1 ; BNE LR5 CR1 pack_batch ;;
{% endif %}
    HALT ;;
