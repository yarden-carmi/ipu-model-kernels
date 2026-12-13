{# Keep split coefficient digits and skip padded tap rows, as in the seed.
   With channels on the input lanes, reduce directly into a scanline lane. #}
{% set ic = (in0_d1 + 127) // 128 %}
{% set oc = (out0_d3 + 127) // 128 %}
{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set digits = stride + 1 %}

{% macro adjust(reg, amount) %}
{% for i in range(0, amount | abs, 255) %}
    {{ 'INC' if amount > 0 else 'DEC' }} {{ reg }} {{ [255, (amount | abs) - i] | min }} ;;
{% endfor %}
{% endmacro %}

{% macro dot(bank) %}
    MULT.RC.VV LR0 {{bank}} 0 LR0 {{full}} {{qi}} ; AGG.SUM LR12 {{full}} ;
{% endmacro %}

{% macro pixels(tag, lo, hi, paired, coeff) %}
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 {% if lo != 1 %}; {{'INC' if lo > 1 else 'DEC'}} LR12 {{(lo - 1) | abs}}{% endif %} ;;
    {% if hi - lo > 1 %}
pixel_{{tag}}:
    {% if paired %}{{dot('R0')}} INC LR12 1 ;;{% endif %}
    {{dot('R1' if paired else 'R0')}} LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ; INC LR11 {{stride * ic}} {% if not paired %}; INC LR12 1{% endif %} ; BLT.S LR12 LR15 pixel_{{tag}} ;;
    {% endif %}
    {{dot('R0')}} INC LR12 1 {% if not paired and ic > 1 %}; INC LR14 1 ; INC LR9 1 ; BLT.S LR14 {{cr.last_ic}} coeff_{{coeff}}{% endif %} ;;
    {% if paired %}{{dot('R1')}} {% if digits == 3 %}SET LR11 LR9{% elif ic > 1 %}INC LR14 1 ; INC LR9 1 ; BLT.S LR14 {{cr.last_ic}} coeff_{{coeff}}{% endif %} ;;
    {% endif %}
{% endmacro %}

{% macro tap(b, x, n) %}
    {% set origin = 128 * b * stride + x - padding %}
    {% set lo = [0, (-origin + stride - 1) // stride] | max %}
    {% set hi = [n, (in0_d3 - origin + stride - 1) // stride] | min %}
    {% if hi <= lo %}
    INC LR7 {{digits * ic}} ;;
    {% else %}
    SET LR9 LR6 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    {{adjust('LR9', (origin + lo * stride) * ic)}}
    {% if digits == 2 and hi - lo > 1 and hi != 2 %}INC LR15 {{hi - 2}} ;;{% endif %}
coeff_{{b}}_{{x}}:
    {% if digits == 3 and hi - lo > 1 %}SET LR15 CR0 ;;{% if hi != 2 %}INC LR15 {{hi - 2}} ;;{% endif %}{% endif %}
    LD.MULT R0 LR7 {{cr.weights}} ; INC LR7 1 ; SET LR11 LR9 ; SET LR12 CR0 ;;
    LD.MULT R1 LR7 {{cr.weights}} ; INC LR7 1 ;;
    {{pixels(b ~ '_' ~ x, lo, hi, true, b ~ '_' ~ x)}}
    {% if digits == 3 %}
    LD.MULT R0 LR7 {{cr.weights}} ; INC LR7 1 ; SET LR12 CR0 {% if hi - lo > 1 %}; DEC LR15 1{% endif %} ;;
    {{pixels(b ~ '_' ~ x ~ '_residual', lo, hi, false, b ~ '_' ~ x)}}
    {% endif %}
    {% endif %}
{% endmacro %}

{% macro block(b) %}
    {% set n = [128, out0_d3 - 128 * b] | min %}
    SET LR7 LR2 ; SET LR5 LR3 ; SET LR6 LR4 ;;
    DEC LR7 1 ; SET LR13 CR0 ;;
    {% if bias %}
    LD.MULT R0 LR7 {{cr.weights}} ; INC LR7 1 ;;
    LD.MULT R1 LR7 {{cr.weights}} ; INC LR7 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;
    MULT.EE LR8 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ;;
    {% if digits == 3 %}
    LD.MULT R0 LR7 {{cr.weights}} ; INC LR7 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ;;
    {% endif %}
    {% else %}
    INC LR7 {{digits}} ; MULT.EE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;
    {% endif %}
ky_{{b}}:
    {% if padding %}
    BLT.S LR5 CR0 skip_{{b}} ;;
    BGE.S LR5 {{cr.height}} skip_{{b}} ;;
    {% endif %}
    {% for x in range(kw) %}{{tap(b, x, n)}}{% endfor %}
    {% if padding %}
    B next_{{b}} ;;
skip_{{b}}:
    INC LR7 {{digits * kw * ic}} ;;
next_{{b}}:
    {% endif %}
    INC LR5 1 ; ADD LR6 LR6 {{cr.pitch}}.L ; INC LR13 1 ; BLT.S LR13 {{cr.tapy}} ky_{{b}} ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail ~ '.L' if b == oc - 1 else full}} {{qo}} {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    DEC LR1 1 ; INC LR8 128 ; SET LR2 CR0 ;;
channel:
    SET LR3 CR0 ; SET LR4 CR0 ;;
    {% if padding %}DEC LR3 {{padding}} ;;{% endif %}
    {% for i in range(padding) %}SUB LR4 LR4 {{cr.pitch}}.L ;;{% endfor %}
row:
    {% for b in range(oc) %}{{block(b)}}{% endfor %}
    INC LR3 {{stride}} ; ADD LR4 LR4 {{cr.pitch}}.H ; BLT.S LR3 {{cr.yend}} row ;;
    ADD LR2 LR2 {{cr.channel_step}} ;;
    BLT.S LR2 {{cr.wr}} channel ;;
    HALT ;;
