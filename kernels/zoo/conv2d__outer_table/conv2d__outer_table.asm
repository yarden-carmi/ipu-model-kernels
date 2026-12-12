{# Seed scalar AGG path, with the reduction now across input channels. #}
{% set ih, iw, oh, ow = in0_d2, in0_d3, out0_d2, out0_d3 %}
{% set ib = (cin + 127) // 128 %}
{% set dw = cin == cout == groups %}
{% set blocks = 1 if dw else ib %}
{% set iq, oq = cr.tensor_qf ~ '.L', cr.tensor_qf ~ '.H' %}
{% set ds, one = cr.data_sizes ~ '.L', cr.data_sizes ~ '.H' %}
{% set samples = 16 %}
{% set unroll_x = blocks == 1 %}
{% macro scale(dst, src, factor) %}
    SET {{dst}} CR0 ; SET LR14 {{src}} ;;
{% for b in range(16) if factor >= 2**b %}
    {% if (factor // 2**b) % 2 %}ADD {{dst}} {{dst}} LR14 ;;{% endif %}
    {% if factor >= 2**(b+1) %}ADD LR14 LR14 LR14 ;;{% endif %}
{% endfor %}
{% endmacro %}

{% macro tap(y, x) %}
{% if not unroll_x %}tap_x{{y}}:{% endif %}
    BLT.S LR11 CR0 skip_x{{y}}_{{x}} ;;
    {# The weight address is valid even if this tap is outside the image. #}
    BGE.S LR11 {{cr.input_dims}}.H skip_x{{y}}_{{x}}
        {% if unroll_x %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
{% for b in range(blocks) %}
    LD.MULT.CYCLIC LR15 {{cr.in0}} LR0 ;;
    {% if not unroll_x %}LD.MULT R0 LR9 {{cr.weights}} ;;{% endif %}
{% for d in range(4) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR7 {{ds}} ; INC LR9 1
        {% if not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
{% endfor %}
    {% if not loop.last %}INC LR15 1 ;;{% endif %}
{% endfor %}
    B next_x{{y}}_{{x}} ;;
skip_x{{y}}_{{x}}:
    INC LR9 {{4 * blocks}} ;;
    {% if blocks > 1 %}INC LR15 {{blocks - 1}} ;;{% endif %}
next_x{{y}}_{{x}}:
    INC LR11 1 ; INC LR15 {{ib - blocks + 1}} ;;
    {% if not unroll_x %}BLT.S LR11 LR13 tap_x{{y}} ;;{% endif %}
{% endmacro %}

{# Retain the seed's centered sub-bin LUT sweep. #}
{% macro activate() %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.MAX ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}
        ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR0 ; INC LR12 {{samples-2}} ;;
sample:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR10 1
        ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ; BLT.S LR10 LR12 sample ;;
    INC LR11 1 ; SET LR10 CR0 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR12 sum ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR15 1 ; INC LR2 4 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;
{% endfor %}
channel:
    SET LR5 CR0 ; SET LR6 CR0 ;;
row:
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; SET LR7 CR0 ; SET LR8 CR0 ;;
pixel:
    SET LR9 LR2 ; LD.MULT R0 LR9 {{cr.weights}} ;;
{% for d in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR7 {{one}} ; INC LR9 1
        {% if not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
{% endfor %}
    SET LR10 LR5 ;;
{% if stride == 2 %}ADD LR10 LR10 LR10 ;;{% endif %}
{% if padding %}DEC LR10 {{padding}} ;;{% endif %}
    {{scale('LR15', 'LR10', iw * ib)}}
    SET LR11 LR6 ;;
{% if stride == 2 %}ADD LR11 LR11 LR11 ;;{% endif %}
{% if padding %}DEC LR11 {{padding}} ;;{% endif %}
    {{scale('LR13', 'LR11', ib)}}
    ADD LR12 LR15 LR13 ;;
{% if dw %}ADD LR12 LR12 LR3 ;;{% endif %}
    SET LR14 LR11 ;;
{% if not unroll_x %}SET LR13 LR11 ;; INC LR13 {{kw}} ;;{% endif %}
{% for y in range(kh) %}
    BLT.S LR10 CR0 skip_y{{y}} ;;
    BGE.S LR10 {{cr.input_dims}}.L skip_y{{y}} ;;
    SET LR15 LR12 ; SET LR11 LR14 ;;
{% for x in range(kw if unroll_x else 1) %}
    {{tap(y, x)}}
{% endfor %}
    B next_y{{y}} ;;
skip_y{{y}}:
    INC LR9 {{4 * blocks * kw}} ;;
next_y{{y}}:
    INC LR10 1 ; ADD LR12 LR12 {{cr.pitch}} ;;
{% endfor %}
    INC LR6 1 ; INC LR7 1 ;;
    BLT.S LR6 {{cr.output_dims}}.H pixel_continue ;;
    SET LR6 CR0 ; INC LR5 1 ; INC LR8 1 ;;
    BGE.S LR5 {{cr.output_dims}}.L flush ;;
    BGE.S LR8 {{cr.pack}} flush ;;
pixel_continue:
    BLT.S LR7 {{cr.counts}}.H pixel ;;
flush:
    {{activate()}}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR5 {{cr.output_dims}}.L row ;;
    ADD LR2 LR2 {{cr.record}} ; INC LR4 1 ;;
{% if dw and ib > 1 %}
    SET LR14 LR4 ;;
    INC.MODP2 LR14 LR0 7 ;;
    BNZ LR14 next_channel ;;
    INC LR3 1 ;;
next_channel:
{% endif %}
    BLT.S LR4 {{cr.counts}}.L channel ;;
    HALT ;;
