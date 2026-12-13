{# Gather the packed keys into feature-major rows for the seed's outer product. #}
{# The recorder's wide, flattened heads view starts each head on a row
   boundary. Compact heads use the token-interleaved view. #}
{% set flat = n > 128 and k > 1 and k <= 128 and 128 % k == 0 and m*k % 128 == 0 and n*k % 128 == 0 and in0_d2 % 128 == 0 and in1_d2 % 128 == 0 and out0_d0 == 1 %}
{% if flat %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR14 {{ cr.k }} ;;
    INC LR10 {{ k//128 }} ; INC LR11 {{ k%128 }} ;;
{% endif %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
key_batch:
    SET LR2 LR1 ; SET LR3 CR0 ; SET LR5 LR13 ;;
key_feature:
    SET LR6 LR2 ; SET LR7 LR3 ; SET LR9 {{ cr.n }} ;;
key_tile:
    SET LR8 CR0 ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
    DEC LR8 1 ;;
{% if flat and k == 64 %}
    SET LR7 LR3 ;;
    INC LR7 64 ; SET LR0 LR9 ;;
    DEC LR0 2 ;;
    BEQ LR0 CR0 flat_pair_last ;;
    SET LR0 CR0 ;;
    INC LR0 128 ;;
    BLE.S LR0 LR9 flat_pair_bound ;;
    SET LR0 LR9 ;;
flat_pair_bound:
    DEC LR0 4 ;;
{% macro gather_half(lane) -%}
    MULT.EE {{ lane }} CR1 0 LR10 {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR8 CR1.L ; INC LR8 1 ;
{%- endmacro %}
flat_pair:
    {{ gather_half('LR3') }} ;;
    {{ gather_half('LR7') }} INC LR6 1 ; DEC LR9 2 ; LD.MULT R0 LR6 {{ cr.in1 }} ; BLT.S LR8 LR0 flat_pair ;;
flat_pair_last:
    {{ gather_half('LR3') }} ;;
    {{ gather_half('LR7') }} INC LR6 1 ; DEC LR9 2 ;;
    BEQ LR9 CR0 key_tail ;;
    B key_full ;;
{% else %}
    BEQ LR11 CR0 key_aligned ;;
{% endif %}
key_token:
    MULT.EE LR7 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR8 CR1.L ; INC LR8 1 ; DEC LR9 1 ; BEQ LR9 CR1 key_tail ;;
    ADD LR7 LR7 LR11 ; ADD LR6 LR6 LR10 ;;
    INC LR0 128 ;;
    BLT.S LR7 LR0 key_ready ;;
    DEC LR7 128 ; INC LR6 1 ;;
key_ready:
    DEC LR0 1 ;;
    BEQ LR8 LR0 key_full ;;
    SET LR0 CR0 ; LD.MULT R0 LR6 {{ cr.in1 }} ; B key_token ;;
key_aligned:
    INC LR0 128 ;;
    BLT.S LR0 LR9 key_aligned_full ;;
    SET LR0 LR9 ; BEQ LR9 CR1 key_aligned_tail ;;
    DEC LR0 3 ; B key_aligned_run ;;
key_aligned_full:
    DEC LR0 2 ;;
key_aligned_run:
    MULT.EE LR7 CR1 0 LR11 {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR8 CR1.L ; INC LR8 1 ; DEC LR9 1 ; ADD LR6 LR6 LR10 ; LD.MULT R0 LR6 {{ cr.in1 }} ; BLT.S LR8 LR0 key_aligned_run ;;
    DEC LR0 126 ;;
    BEQ LR0 CR0 key_full ;;
key_aligned_tail:
    MULT.EE LR7 CR1 0 LR11 {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR8 CR1.L ; INC LR8 1 ; DEC LR9 1 ; SET LR0 CR0 ; B key_tail ;;
key_full:
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L {{ cr.keys }} LR4 ; SET LR0 CR0 ;;
    INC LR4 1 ; B key_tile ;;
key_tail:
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.H {{ cr.qf_in1 }}.L {{ cr.keys }} LR4 ; INC.MODP2 LR3 CR1 7 ; DEC LR5 1 ;;
    INC LR4 1 ;;
{% if flat %}
    DEC LR14 1 ; BNE LR14 CR1 key_more ;;
    SET LR0 {{ cr.n }} ; SET LR14 {{ cr.k }} ; SET LR3 CR0 ;;
{# Convert the token count to rows using chunks of 128/k tokens. #}
flat_key_head:
    INC LR2 1 ; DEC LR0 {{ 128//k }} ;;
    BNE LR0 CR0 flat_key_head ;;
{% else %}
    BNE LR3 CR0 key_more ;;
    INC LR2 1 ;;
{% endif %}
key_more:
    BNE LR5 CR0 key_feature ;;
    ADD LR1 LR1 LR12 ; DEC LR15 1 ; BNE LR15 CR1 key_batch ;;
{% if flat %}
    SET LR14 CR0 ;;
{% endif %}

{# Broadcast a query feature across the current tile of key tokens. #}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro load_b() -%}
    LD.MULT.CYCLIC LR9 {{ cr.keys }} LR0 ;
{%- endmacro %}
{% macro store(half, ptr='LR4') -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ ptr }} ;
{%- endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
head:
    ADD LR12 LR2 {{ cr.k }} ;;
    BLT.S LR13 LR12 row_order ;;
    BEQ {{ cr.k }} CR1 row_order ;;
    SET LR10 CR0 ;;
by_tile:
    SET LR7 LR1 ; SET LR8 {{ cr.m_heads }}.L ; SET LR11 LR4 ;;
    INC LR10 1 ;;
by_row:
    ADD LR9 LR3 LR10 ; SET LR12 {{ cr.k }} ; SET LR15 LR2 ;;
    DEC LR9 1 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    {{ load_b() }} DEC LR12 2 ;;
    {{ mac(true) }} ADD LR9 LR9 {{ cr.tiles }} ; {{ load_b() }} BEQ LR12 CR0 by_last ;;
by_reduce:
    {{ mac() }} INC LR15 1 ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ; {{ load_b() }} BNE LR12 CR1 by_reduce ;;
by_last:
    {{ mac() }} INC LR15 1 ; ADD LR9 LR9 {{ cr.tiles }} ; BEQ LR10 {{ cr.tiles }} by_tail ;;
    {{ store('L', 'LR11') }} ADD LR7 LR7 {{ cr.arows }} ; B by_next ;;
by_tail:
    {{ store('H', 'LR11') }} ADD LR7 LR7 {{ cr.arows }} ;;
by_next:
{% if flat %}
    SUB LR7 LR7 {{ cr.arows }} ; INC.MODP2 LR2 {{ cr.k }} 7 ;;
    BNE LR2 CR0 flat_next_row ;;
    INC LR7 1 ;;
flat_next_row:
{% endif %}
    ADD LR11 LR11 {{ cr.tiles }} ; DEC LR8 1 ; BNE LR8 CR1 by_row ;;
    INC LR4 1 ; BLT.S LR10 {{ cr.tiles }} by_tile ;;
    SUB LR4 LR11 LR10 ;;
    INC LR4 1 ; B next_head ;;
row_order:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR10 CR0 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR11 LR7 ; SET LR12 {{ cr.k }} ;;
    SET LR15 LR2 ; {{ load_b() }} ADD LR11 LR2 {{ cr.k }} ;;
    BLT.S LR13 LR11 crossed ;;
    BEQ LR12 CR1 crossed ;;
    {{ mac(true) }} ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ; {{ load_b() }} ;;
    SET LR11 CR1 ; BEQ LR12 CR1 fast_last ;;
    INC LR11 1 ;;
fast_reduce:
    {{ mac() }} INC LR15 1 ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ; {{ load_b() }} BNE LR12 LR11 fast_reduce ;;
fast_last:
    {{ mac() }} INC LR15 1 ; ADD LR9 LR9 {{ cr.tiles }} ; B store_tile ;;
crossed:
    SET LR11 LR7 ;;
    {{ mac(true) }} ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ; BEQ LR12 CR1 store_tile ;;
advance:
    INC.MODP2 LR15 CR1 7 ; {{ load_b() }} ;;
    BNE LR15 CR0 inner ;;
    INC LR11 1 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
inner:
    {{ mac() }} ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ; BNE LR12 CR1 advance ;;
store_tile:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} store_full ;;
    {{ store('H') }} ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ;;
    INC LR4 1 ; BLT.S LR8 {{ cr.m_heads }}.L row ;;
next_head:
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    SUB LR3 LR9 LR10 ; INC LR6 1 ; ADD LR2 LR2 {{ cr.k }} ;;
    INC LR3 1 ;;
{% if flat %}
    SET LR1 LR7 ; SET LR2 CR0 ; B head ;;
{% endif %}
normalize_head:
    BLT.S LR2 LR13 normalized_head ;;
    DEC LR2 128 ; INC LR1 1 ; B normalize_head ;;
normalized_head:
    BLT.S LR6 {{ cr.m_heads }}.H head ;;
    ADD LR1 LR1 LR14 ; SET LR6 CR0 ; SET LR2 CR0 ; B head ;;
store_full:
    {{ store('L') }} B reload_tile ;;
reload_tile:
    LD.MULT R0 LR7 {{ cr.in0 }} ; INC LR4 1 ; B tile ;;
done:
    HALT ;;
