{% set ib = (cin + 127) // 128 %}
{% set ob = (cout + 127) // 128 %}
{% set dw = cin == cout == groups %}
{% set reduce = not dw and cout <= 8 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.ds_pair ~ '.L' %}
{% set sq = cr.limits ~ '.H' %}
{% set py = 0 if h == 1 and kh == 1 else padding %}

{# Broadcast one input channel over the output-channel row. #}
{% macro dense(n, tag) %}
    SET LR13 CR0 ; SET LR14 CR0 ; LD.MULT R0 LR12 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR7 {{cr.weights}} LR0 ;;
    {% if n <= 4 %}
    {% for c in range(n) %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{q}} ; ACC.ADD{% if not loop.last %} ; INC LR13 1 ; LD.MULT.CYCLIC LR7 {{cr.weights}} LR0 ; INC LR7 1{% endif %} ;;
    {% endfor %}
    {% else %}
    DEC LR13 1 ; INC LR14 {{n - 2}} ;;
dot_{{tag}}:
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR13 1 ; LD.MULT.CYCLIC LR7 {{cr.weights}} LR0 ; INC LR7 1 ; BLT.S LR13 LR14 dot_{{tag}} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{q}} ; ACC.ADD ;;
    {% endif %}
    INC LR7 1 ;;
{% endmacro %}

{% macro tap(x) %}
    BLT.S LR10 CR0 skip_x{{x}} ;;
    BGE.S LR10 {{cr.input_dims}}.H skip_x{{x}} ;;
    {% if dw %}
    ADD LR12 LR8 LR5 ; LD.MULT R0 LR7 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR12 {{cr.in0}} LR0 ; INC LR7 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ;;
    {% elif reduce %}
    SET LR13 CR0 ; SET LR14 CR0 ;;
    {% if cout > 1 %}INC LR14 {{cout - 1}} ;;{% endif %}
reduce_{{x}}:
    SET LR12 LR8 ; LD.MULT R0 LR7 {{cr.weights}} ;;
    {% for b in range(ib) %}
    LD.MULT.CYCLIC LR12 {{cr.in0}} LR0 ; INC LR7 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR13 {{ds}} ; LD.MULT R0 LR7 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR13 {{ds}} ; INC LR7 1 {% if not loop.last %}; INC LR12 1 ; LD.MULT R0 LR7 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% if cout > 1 %}INC LR13 1 ; BLT.S LR13 LR14 reduce_{{x}} ;;{% endif %}
    {% else %}
    SET LR12 LR8 ; SET LR15 LR8 ;;
    {% if cin >= 256 %}INC LR15 {{cin // 128 - 1}} ;;{% endif %}
    {% if cin >= 128 %}
chunk_{{x}}:
    {{dense(128, x ~ '_full')}}
    INC LR12 1 ; BLT.S LR12 LR15 chunk_{{x}} ;;
    {% endif %}
    {% if cin % 128 %}{{dense(cin % 128, x ~ '_tail')}}{% endif %}
    {% endif %}
    B next_x{{x}} ;;
skip_x{{x}}:
    ADD LR7 LR7 {{cr.tapsteps}}.L ;;
next_x{{x}}:
    INC LR10 1 ; INC LR8 {{ib}} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR15 CR0 ;;
    SUB LR4 LR4 {{cr.origin}} ; DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;{% endfor %}
row:
    SET LR3 CR0 ;;
pixel:
    SET LR5 CR0 ; SET LR7 CR0 ;;
    INC LR7 5 ;;
block:
    LD.MULT R0 LR7 {{cr.weights}} ; SET LR8 LR4 ; SET LR9 LR2 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR7 1 {% if py %}; DEC LR9 {{py}}{% endif %} ;;
ky:
    SET LR10 LR3 ; BLT.S LR9 CR0 skip_y ;;
    BGE.S LR9 {{cr.input_dims}}.L skip_y {% if padding %}; DEC LR10 {{padding}}{% endif %} ;;
    {% for x in range(kw) %}{{tap(x)}}{% endfor %}
    B next_y ;;
skip_y:
    ADD LR7 LR7 {{cr.tapsteps}}.H ; INC LR8 {{kw * ib}} ;;
next_y:
    {% if kh > 1 %}
    SET LR15 LR2 ; INC LR9 1 ; ADD LR8 LR8 {{cr.rowsteps}}.L ;;
    {% set end = kh - py %}
    {% if end %}{{'INC' if end > 0 else 'DEC'}} LR15 {{end|abs}} ;;{% endif %}
    BLT.S LR9 LR15 ky ;;
    {% endif %}

    {# Preserve the starter's sub-bin LUT averaging, now on channel rows. #}
    SET LR10 CR0 ; SET LR11 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; LD.MULT R0 LR11 {{cr.weights}} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ; ACTIVATE.QUANTIZE generic {{ds}} {{sq}} {{cr.samples}} LR10 ;;
    {% for i in range(15) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{sq}} {{cr.samples}} LR10 ;;
    {% endfor %}
    INC LR11 1 ; SET LR10 CR0 ;;
    LD.MULT R0 LR11 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    {% for i in range(14) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    {% endfor %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD {% if reduce and act_out0 == 'gelu' %}; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}{% endif %} ;;
    {% if reduce and act_out0 == 'gelu' %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ds}} {{sq}} {{cr.samples}} LR0 ;;
    LD.MULT R0 LR0 {{cr.samples}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{sq}} ; ACC.ADD.FIRST ;;
    {% endif %}
    {% if ob > 1 %}
    BGE.S LR5 {{cr.limits}}.L tail ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; INC LR5 1 ; B block ;;
tail:
    {% endif %}
    ACTIVATE.QUANTIZE identity {{cr.ds_pair}}.H {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; INC LR3 {{stride}} ; INC LR4 {{stride * ib}} ;;
    BLT.S LR3 {{cr.output_dims}}.H pixel ;;
    INC LR2 {{stride}} ; ADD LR4 LR4 {{cr.rowsteps}}.H ;;
    BLT.S LR2 {{cr.output_dims}}.L row ;;
    HALT ;;
