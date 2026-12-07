{% set nc = (out0_d2 + 127) // 128 %}
# Route four pixels from each of two channels in one reshape. In each
# quad row, the two stride selectors encode the pixel and the other bits
# encode 32 consecutive channels.
{% macro peel(parity, channels, half) %}
{% set groups = (channels+31)//32 %}
{% for g in range(groups) %}
{% set pairs = [16, channels//2-16*g]|min %}
    SET LR4 {{ cr.quad_lo }} ; SET LR5 {{ cr.quad_hi }}{% if g == 0 %} ; SET LR6 CR{{ parity }} ; LD.MULT R0 LR6 {{ cr.pairs }}{% endif %} ;;
{% if pairs < 16 %}
    MULT.VE LR0 CR0 0 LR0 {{ cr.active }}.L {{ cr.packed_config }}.H ; ACC.ADD.FIRST ;;
{% endif %}
{% for k in range(pairs) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.packed_config }}.H ; ACC.RESHAPE LRD2 LRD4 0 ; INC LR6 2
     {%- if k %} ; ADDBI LRD4 {{ 20 if k % 4 == 0 else 4 }}{% endif %}
     {%- if k == 0 %} ; {% if g == 0 %}SET LR7 CR0{% else %}INC LR7 1{% endif %}{% endif %}
     {%- if not loop.last or g+1 < groups %} ; LD.MULT R0 LR6 {{ cr.pairs }}{% endif %}
     {%- if loop.last %} ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.packed_config }}.H {{ cr.quads }} LR7{% endif %} ;;
{% endfor %}
{% endfor %}
    SET LR4 LR10 ; LD.MULT R0 LR0 {{ cr.quads }} ;;
{% for h,v in [('on','on'),('on_inv','on'),('on','on_inv'),('on_inv','on_inv')] %}
{% set pixel = loop.index0 %}
{% for g in range(groups) %}
    MULT.VE LR0 {{ cr.down }} 0 LR0 {{ cr.active }}.L {{ cr.packed_config }}.H ; ACC.STRIDE 16 {{h}} {{v}} LR7
     {%- if g %} ; INC LR7 1{% else %} ; SET LR7 CR0{% if pixel or parity %} ; INC LR4 {{ 2*nc if pixel else nc }}{% endif %}{% endif %}
     {%- if not loop.last %} ; {% if g == 0 %}SET LR6 CR1{% else %}INC LR6 1{% endif %} ; LD.MULT R0 LR6 {{ cr.quads }}
     {%- else %} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4{% if pixel < 3 %} ; LD.MULT R0 LR0 {{ cr.quads }}{% endif %}{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
# Pack two channels per row, with separate rows for even and odd pixels.
# Scale within scratch to keep very small values above the NX8 floor.
{% macro chunk(tag, channels, half) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    DEC LR6 1 ; INC LR7 {{channels//2-1}} ; INC LR8 2 ;;
    SET LR2 CR0 ;;
    INC LR2 128 ;;
pack_{{tag}}:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    ADD LR1 LR1 {{ cr.packed_config }}.L ; LD.MULT R1 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.up }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 16 on off LR0 ; ADD LR1 LR1 {{ cr.packed_config }}.L ;;
    MULT.VE LR2 {{ cr.up }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 16 on off LR8 ; INC LR6 1 ; ACTIVATE.QUANTIZE relu {{ cr.active }}.L {{ cr.packed_config }}.H {{ cr.pairs }} LR6 ;;
    MULT.VE LR0 {{ cr.up }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 16 on_inv off LR0 ;;
    MULT.VE LR2 {{ cr.up }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 16 on_inv off LR8 ; INC LR6 1 ; ACTIVATE.QUANTIZE relu {{ cr.active }}.L {{ cr.packed_config }}.H {{ cr.pairs }} LR6 ; DEC LR7 1 ; BLT.S LR0 LR7 pack_{{tag}} ;;
    SET LR8 CR0 ; SET LR10 LR11 ; SET LR2 {{ cr.pair_lo }} ;;
    INC LR8 15 ; SET LR3 {{ cr.pair_hi }} ;;
pixel_{{tag}}:
    {{ peel(0, channels, half) }}
    {{ peel(1, channels, half) }}
    ADDBI LRD2 4 ; INC LR10 {{8*nc}} ; DEC LR8 1 ; BLT.S LR0 LR8 pixel_{{tag}} ;;
{% endmacro %}
tile:
    SET LR1 LR15 ; SET LR11 LR12 ; SET LR13 CR0 ;;
{% if nc > 1 %}
    INC LR13 {{nc-2}} ;;
full:
    {{ chunk('full', 128, 'L') }}
    INC LR11 1 ; DEC LR13 1 ; BLT.S LR0 LR13 full ;;
{% endif %}
    {{ chunk('last', (out0_d2-1)%128+1, 'H') }}
    SET LR12 LR10 ; ADD LR2 LR0 {{ cr.packed_config }}.L ; INC LR15 1 ;;
    DEC LR2 1 {% if nc > 1 %}; DEC LR12 {{nc-1}}{% endif %} ;;
    BGE.S LR12 LR9 done ;;
    INC LR14 1 ; BLT.S LR14 LR2 tile ;;
    SET LR14 CR0 ; SUB LR15 LR1 LR2 ; BEQ LR0 CR0 tile ;;
done:
    HALT ;;
