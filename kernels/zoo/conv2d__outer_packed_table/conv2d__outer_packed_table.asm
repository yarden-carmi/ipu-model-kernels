{# Channel-row dot products collect directly into the packed output row. #}
{% set rank4 = h > 1 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.ds_pair ~ '.L' %}
{% set ib = (cin + 127) // 128 %}
{% set packed_input = cin % 128 != 0 %}
{% set phased = cin % 16 != 0 %}
{% set db = (cin + (15 if phased else 0) + 127) // 128 %}
{% set tr = 2 * db * (16 if phased else 1) %}
{% set iw = in0_d3 if rank4 else in0_d2 %}
{% set ig = (cin + 7) // 8 %}
{% set cached = packed_input and not phased and not rank4 and (kw * cin + 112) <= 512 %}
{% set samples = 16 %}
{% set contiguous = not rank4 and not padding and not packed_input %}
{% set ow = out0_d3 if rank4 else out0_d2 %}
{% set pitch = cr.pitch_pair ~ '.L' %}

{% macro dot(n, ready=false) %}
    {% if not ready %}
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ;;
    {% endif %}
    {% for c in range(n) %}
    LD.MULT R0 LR2 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR6 {{ds}} ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR6 {{ds}} ; INC LR2 1 ; INC LR10 1
    {% if not loop.last %}; LD.MULT.CYCLIC LR10 {{cr.in0}} LR0{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro packed_address(tag, delta) %}
    # LR8 is the valid tap x. Split it into a 16-pixel group and a
    # position within that group; unpack only the cyclic read address.
    SET LR10 LR9 ; SET LR7 CR0 ; SET LR11 LR2 ;;
    INC.MODP2 LR8 CR0 4 ;;
    {% if delta %}
    SET LR15 LR3 ;;
    INC.MODP2 LR15 CR0 4 ;;
    {% if delta < 0 %}
    BLT.S LR8 LR15 address_group_{{tag}} ;;
    DEC LR10 {{ig}} ;;
    {% else %}
    BLT.S LR15 LR8 address_group_{{tag}} ;;
    INC LR10 {{ig}} ;;
    {% endif %}
address_group_{{tag}}:
    {% endif %}
    {% for b in range(3, -1, -1) %}
    SET LR15 CR0 ;;
    INC LR15 {{2 ** b}} ;;
    BLT.S LR8 LR15 address_{{tag}}_{{b}} ;;
    DEC LR8 {{2 ** b}} ; INC LR10 {{2 ** b * cin // 128}} ; INC LR7 {{2 ** b * cin % 128}} ;;
    {% if phased %}INC LR11 {{(2 ** b) * 2 * db}} ;;{% endif %}
address_{{tag}}_{{b}}:
    {% endfor %}
    SET LR15 CR0 ;;
    INC LR15 128 ;;
carry_{{tag}}:
    BLT.S LR7 LR15 aligned_{{tag}} ;;
    DEC LR7 128 ; INC LR10 1 ; B carry_{{tag}} ;;
aligned_{{tag}}:
{% endmacro %}

{% macro packed_dot(tag) %}
    {{packed_address(tag, tag - padding)}}
    {% if phased %}
    SET LR8 LR7 ;;
    INC.MODP2 LR8 CR0 4 ;;
    SUB LR7 LR7 LR8 ;;
    ADD LR8 LR8 LR7 ;;
    {% else %}
    SET LR8 LR7 ;;
    {% endif %}
    {% for n in range(cin // 255) %}INC LR8 255 ;;{% endfor %}
    INC LR8 {{cin % 255}} ;;
    {% for b in range(db) %}
    {% if b %}BGE.S CR0 LR8 dot_end_{{tag}} ;;{% endif %}
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; INC LR10 1 ;;
    BEQ LR7 CR0 dot_loaded_{{tag}}_{{b}} ;;
    BGE.S LR15 LR8 dot_loaded_{{tag}}_{{b}} ;;
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR15 ;;
dot_loaded_{{tag}}_{{b}}:
    LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR6 {{ds}} ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR6 {{ds}} ; INC LR11 1 {% if not loop.last %}; DEC LR8 128{% endif %} ;;
    {% endfor %}
dot_end_{{tag}}:
    INC LR2 {{tr}} ;;
{% endmacro %}

{% macro store(lanes) %}
    SET LR10 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    {% if act_out0 == 'gelu' %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{lanes}} {{oq}} {{cr.out0}} LR1 ;;
    {% else %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR12 1 ; LD.MULT R0 LR12 {{cr.weights}} ;;
    {% for i in range(samples) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{lanes}} {{oq}} {{cr.samples}} LR10
    {% if i %}; INC LR10 1{% endif %}
    {% if loop.first or loop.last %}; INC LR12 1 ; LD.MULT R0 LR12 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    SET LR10 CR0 ; LD.MULT.CYCLIC LR0 {{cr.samples}} LR0 ;;
    {% for i in range(samples) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
    {% if not loop.last %}; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0
    {% else %}; ACTIVATE.QUANTIZE identity {{lanes}} {{oq}} {{cr.out0}} LR1{% endif %} ;;
    {% endfor %}
    {% endif %}
    INC LR1 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
    DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;{% endfor %}
    SET LR4 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
    {% if rank4 and padding %}SUB LR13 LR13 LR14 ;;{% endif %}
output_y:
    SET LR3 CR0 ; SET LR5 LR13 ;;
    {% if padding and not packed_input %}DEC LR5 {{padding * ib}} ;;{% endif %}
group:
    SET LR14 CR0 ; SET LR6 CR0 ;;
    INC LR14 16 ;;
packed_pixel:
    SET LR2 CR0 ;;
    INC LR2 4 ;;
    {% if cached %}
    # Cache the entire window once, before the loop over output channels.
    SET LR9 LR5 ; SET LR8 LR3 ;;
    {% if padding %}DEC LR8 {{padding}} ;;{% endif %}
    {{packed_address('window', -padding)}}
    SET LR15 CR0 ;;
    {% for i in range((kw * cin + 112 + 127) // 128) %}
    BLT.S LR10 CR0 window_skip_{{i}} ;;
    BGE.S LR10 {{pitch}} window_skip_{{i}} ;;
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR15 ;;
window_skip_{{i}}:
    {% if not loop.last %}INC LR10 1 ; INC LR15 128 ;;{% endif %}
    {% endfor %}
    SET LR15 CR0 ;;
    INC LR15 128 ;;
    {% endif %}
packed_channel:
    LD.MULT R0 LR2 {{cr.weights}} {% if contiguous %}; SET LR10 LR5{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; AGG.SUM.FIRST LR6 {{cr.one_lane}}.L ; INC LR2 1 {% if contiguous %}; LD.MULT.CYCLIC LR10 {{cr.in0}} LR0{% endif %} ;;
    {% if contiguous %}
    {{dot(kw * ib, true)}}
    {% elif cached %}
    SET LR11 LR7 ; SET LR8 LR3 ;;
    {% if padding %}DEC LR8 {{padding}} ;;{% endif %}
    {% for x in range(kw) %}
    {% if padding %}
    BLT.S LR8 CR0 cached_skip_{{x}} ;;
    BGE.S LR8 {{cr.idims}}.L cached_skip_{{x}} ;;
    {% endif %}
    LD.MULT R0 LR2 {{cr.weights}} ;;
    {% for b in range(db) %}
    MULT.RC.VV LR11 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR6 {{ds}} ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.weights}} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ds}} {{q}} {% if not loop.last %}; INC LR11 128{% endif %} ; AGG.SUM LR6 {{ds}} ; INC LR2 1 {% if not loop.last %}; LD.MULT R0 LR2 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% if padding %}
    B cached_next_{{x}} ;;
cached_skip_{{x}}:
    INC LR2 {{tr}} ;;
cached_next_{{x}}:
    {% endif %}
    {% if not loop.last %}INC LR11 {{cin - 128 * (db - 1)}} ; INC LR8 1 ;;{% endif %}
    {% endfor %}
    {% else %}
    SET LR11 LR4 ; SET LR9 LR5 ; SET LR12 CR0 ;;
    {% if rank4 and padding %}DEC LR11 {{padding}} ;;{% endif %}
    INC LR12 {{kh if rank4 else 1}} ;;
packed_tap_y:
    {% if rank4 and padding %}
    BLT.S LR11 CR0 packed_skip_y ;;
    BGE.S LR11 {{cr.idims}}.L packed_skip_y ;;
    {% endif %}
    SET LR8 LR3 ; SET LR7 LR9 ;;
    {% if padding %}DEC LR8 {{padding}} ;;{% endif %}
    {% for x in range(kw) %}
    {% if packed_input %}
    SET LR8 LR3 ;;
    {% if x != padding %}{{'INC' if x > padding else 'DEC'}} LR8 {{(x - padding) | abs}} ;;{% endif %}
    {% endif %}
    {% if padding %}
    BLT.S LR8 CR0 packed_skip_x{{x}} ;;
    BGE.S LR8 {{cr.idims}}.{{'H' if rank4 else 'L'}} packed_skip_x{{x}} ;;
    {% endif %}
    {# The shared dot macro advances its weight pointer in LR11. #}
    {% if packed_input %}
    {{packed_dot(x)}}
    {% else %}
    SET LR10 LR7 ;;
    {{dot(ib)}}
    {% endif %}
    {% if padding %}
    B packed_next_x{{x}} ;;
packed_skip_x{{x}}:
    INC LR2 {{tr}} ;;
packed_next_x{{x}}:
    {% endif %}
    {% if not loop.last and not packed_input %}INC LR7 {{ib}} ; INC LR8 1 ;;{% endif %}
    {% endfor %}
    {% if rank4 and padding %}
    B packed_next_y ;;
packed_skip_y:
    {% for x in range(kw) %}INC LR2 {{tr}} ;;{% endfor %}
packed_next_y:
    {% endif %}
    {% if rank4 %}
    ADD LR9 LR9 {{pitch}} ; DEC LR12 1 ;;
    SET LR11 LR4 ; {{'INC' if kh >= padding else 'DEC'}} LR11 {{(kh - padding) | abs}} ; SUB LR11 LR11 LR12 ;;
    BLT.S CR0 LR12 packed_tap_y ;;
    {% endif %}
    {% endif %}
    INC LR6 1 ;;
    {% if cout >= 8 %}
    BLT.S LR6 LR15 packed_row_open ;;
    {{store(ds)}}
    SET LR6 CR0 ;;
packed_row_open:
    {% endif %}
    {% if cout > 1 %}
    BLT.S LR2 {{cr.weight_end}} packed_channel ;;
    {% endif %}
    INC LR3 {{stride}} {% if not packed_input %}; INC LR5 {{stride * ib}}{% endif %} ; DEC LR14 1 ;;
    {% if packed_input %}
    SET LR8 LR3 ;;
    INC.MODP2 LR8 CR0 4 ;;
    BNE LR8 CR0 packed_input_group_ready ;;
    INC LR5 {{ig}} ;;
packed_input_group_ready:
    {% endif %}
    BGE.S LR3 {{cr.limits}}.{{'H' if rank4 else 'L'}} packed_final_group ;;
    BLT.S CR0 LR14 packed_pixel ;;
    {% if 16 * cout % 128 %}{{store(cr.pitch_pair ~ '.H')}}{% endif %}
    B group ;;
packed_final_group:
    {% set last_pixels = (ow - 1) % 16 + 1 %}
    {% if last_pixels * cout % 128 %}{{store(cr.ds_pair ~ '.H')}}{% endif %}
    {% if rank4 %}
    {% set gap = (16 * cout + 127) // 128 - (last_pixels * cout + 127) // 128 %}
    INC LR4 {{stride}} ; ADD LR13 LR13 {{cr.steps}} {% if gap %}; INC LR1 {{gap}}{% endif %} ;;
    BLT.S LR4 {{cr.limits}}.L output_y ;;
    {% endif %}
    HALT ;;
