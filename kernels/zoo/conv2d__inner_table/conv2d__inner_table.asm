{# The original channel dot is evaluated for a full row of output positions.
   Weight rows now supply scalar coefficients instead of a vector of channels. #}
{% set q = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.ds_pair ~ '.L' %}
{% set ip = (in0_d2 + 127) // 128 %}
{% set op = (out0_d2 + 127) // 128 %}
{% set blockrows = 2 * ((cin + 127) // 128) %}
{% set offsets = kw if h > 1 else 1 %}
{% set taps = kh if h > 1 else kw %}
{% set full = 1 if stride == 2 else 0 %}
{% macro set_positive(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for k in range(value // 255) %}INC {{reg}} 255 ;;{% endfor %}
    {% if value % 255 %}INC {{reg}} {{value % 255}} ;;{% endif %}
{% endmacro %}

{% macro dot(tag, dx, center, neighbor) %}
    # LR6 and LR7 step through the center and spill rows of successive channels.
    ADD LR6 LR15 LR4 ; SET LR8 CR0 ; SET LR11 LR9 ;;
    ADD LR14 LR6 {{cr.channel_span}} ; SET LR7 LR6 ;;
    {% if dx %}
    {{'INC' if dx > 0 else 'DEC'}} LR11 {{dx | abs}} {% if neighbor %}; {{'INC' if dx > 0 else 'DEC'}} LR7 1{% endif %} ;;
    {% if not neighbor and not (stride == 2 and dx == 1) %}LD.MULT.CYCLIC LR0 {{cr.weights}} {{'LR10' if dx > 0 else 'LR0'}} ;;{% endif %}
    {% endif %}
    LD.MULT.CYCLIC {{'LR6 ' ~ cr.in0 if center else 'LR0 ' ~ cr.weights}} LR9 ;;
block_{{tag}}:
    LD.MULT R0 LR2 {{cr.weights}} ; SET LR8 CR0 ; SET LR13 CR0 ;;
    LD.MULT R1 LR2 {{cr.weights}} ; INC LR2 1 ; INC LR13 127 ; DEC LR8 1 ;;
channel_{{tag}}:
    {% if neighbor %}LD.MULT.CYCLIC LR7 {{cr.in0}} {{'LR10' if dx > 0 else 'LR0'}} ;;{% endif %}
    MULT.RC.VE LR11 LR8 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR8 1 {% if neighbor %}; ADD LR7 LR7 {{cr.lane_end}}.H{% endif %} ; BEQ LR6 LR14 last_{{tag}} ;;
    MULT.RC.VE LR11 LR13 0 LR0 {{ds}} {{q}} ; ACC.ADD ; ADD LR6 LR6 {{cr.lane_end}}.H ; INC LR13 1
    {% if center %}; LD.MULT.CYCLIC LR6 {{cr.in0}} LR9{% endif %} ; BLT.S LR13 {{cr.lane_end}}.L channel_{{tag}} ;;
    INC LR2 1 ; B block_{{tag}} ;;
last_{{tag}}:
    MULT.RC.VE LR11 LR13 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR2 1 ; INC LR13 1 ;;
{% endmacro %}

{% macro tap(t) %}
    {% set dx = t - padding %}
    {% if dx and not (stride == 2 and dx == 1) %}
    # Read a real spill row only on the interior side of the image.
    {% if dx < 0 %}
    BEQ LR4 CR0 edge_{{t}} ;;
    {% if op * stride > ip %}BGE.S LR4 {{cr.dimensions}}.L spill_{{t}} ;;{% endif %}
    {% else %}
    SET LR11 LR4 ;;
    INC LR11 1 ;;
    BGE.S LR11 {{cr.dimensions}}.L edge_{{t}} ;;
    {% endif %}
    {{dot(t ~ '_inner', dx, true, true)}}
    B next_{{t}} ;;
    {% if dx < 0 and op * stride > ip %}
spill_{{t}}:
    {{dot(t ~ '_spill', dx, false, true)}}
    B next_{{t}} ;;
    {% endif %}
edge_{{t}}:
    {% endif %}
    BGE.S LR4 {{cr.dimensions}}.L skip_{{t}} ;;
    {{dot(t ~ '_edge', dx, true, false)}}
    B next_{{t}} ;;
skip_{{t}}:
    INC LR2 {{blockrows}} ;;
next_{{t}}:
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    INC LR9 128 ; INC LR10 255 ; DEC LR14 1 ;;
    INC LR10 1 ; INC LR2 2 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR14 ; INC LR14 1 ;;{% endfor %}
    {% if stride == 2 %}LD.MASK LR0 {{cr.mask}} ;;{% endif %}
output_channel:
    SET LR3 CR0 ; SET LR5 CR0 ;;
    {% if h > 1 and padding %}DEC LR5 {{padding * ip}} ;;{% endif %}
outer_position:
    SET LR4 CR0 ; SET LR12 CR0 ;;
spatial_row:
    SET LR15 LR5 {% if h > 1 %}; SET LR12 LR3{% endif %} ; LD.MULT R0 LR2 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR2 1
    {% if h > 1 and padding %}; DEC LR12 {{padding}}{% endif %} ;;
outer_tap:
    {% if h > 1 %}
    {{set_positive('LR11', in0_d3)}}
    BLT.S LR12 CR0 skip_outer ;;
    BGE.S LR12 LR11 skip_outer ;;
    {% endif %}
    {% for t in range(taps) %}{{tap(t)}}{% endfor %}
    {% if h > 1 %}
    B advance_outer ;;
skip_outer:
    INC LR2 {{taps * blockrows}} ;;
advance_outer:
    INC LR12 1 ; INC LR15 {{ip}} ;;
    SET LR11 LR3 ;;
    {{'INC' if offsets >= padding else 'DEC'}} LR11 {{(offsets - padding) | abs}} ;;
    BLT.S LR12 LR11 outer_tap ;;
    {% endif %}
    {% if stride == 2 %}
    {% if h == 1 %}SET LR13 LR12 ;;
    {% else %}SET LR13 LR4 ;;
    INC.MODP2 LR13 CR0 1 ;;
    {% endif %}
    SET LR14 CR1 ; LD.MULT R0 LR14 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.samples}} LR13 ;;
    INC LR4 1 ;;
    BNE LR13 CR0 compact ;;
    BGE.S LR4 {{cr.dimensions}}.H compact_tail ;;
    {% if h == 1 %}INC LR12 1 ;{% endif %} SUB LR2 LR2 {{cr.weight_block}} ; B spatial_row ;;
compact:
    LD.MULT R1 LR13 {{cr.samples}} ;;
compact_tail:
    LD.MULT R0 LR0 {{cr.samples}} ;;
    MULT.VE LR0 CR1 {{full}} LR0 {{ds}} {{oq}} ; ACC.STRIDE 64 on off LR0 ;;
    BEQ LR13 CR0 compact_done ;;
    INC LR13 1 ;;
    MULT.VE LR9 CR1 {{full}} LR0 {{ds}} {{oq}} ; ACC.STRIDE 64 on off LR13 ;;
compact_done:
    {% if h == 1 %}SET LR12 CR0 ;;{% endif %}
    {% else %}INC LR4 1 ;;{% endif %}
    SET LR14 CR1 ; LD.MULT R0 LR14 {{cr.weights}} ;;
    BGE.S LR4 {{cr.dimensions}}.H store_tail ;;
    MULT.VE LR0 CR1 {{full}} LR0 {{ds}} {{q}} ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; SUB LR2 LR2 {{cr.weight_block}} ; B spatial_row ;;
store_tail:
    MULT.VE LR0 CR1 {{full}} LR0 {{ds}} {{q}} ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{cr.ds_pair}}.H {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
    {% if h > 1 %}
    INC LR3 {{stride}} ; INC LR5 {{stride * ip}} ;;
    {{set_positive('LR11', out0_d3 * stride)}}
    BGE.S LR3 LR11 advance_channel ;;
    SUB LR2 LR2 {{cr.weight_block}} ; B outer_position ;;
advance_channel:
    # Channel planes are separated by the complete input spatial footprint.
    {% endif %}
    BLT.S LR2 {{cr.weight_end}} output_channel ;;
    HALT ;;
