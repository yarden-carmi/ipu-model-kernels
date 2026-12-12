{% set ib = (in0_d1 + 127) // 128 %}
{% set dw = cin == groups == cout %}
{% set blocks = 1 if dw else ib %}
{% set pack = 9 if out0_d3 == 32 else 1 %}
{% set run = pack * out0_d3 %}
{% set tail = (out0_d2 % pack) * out0_d3 %}
{% set digits = 4 %}
{% set samples = 128 if dw else 16 %}
{% set q = cr.input_formats ~ '.L' %}
{% set oq = cr.input_formats ~ '.H' %}
{% set sq = cr.extra ~ '.H' %}
{% set ds = cr.ds_pair ~ '.L' %}
{% macro tap(x) %}
    {% if x < padding %}BLT.S LR10 CR0 skip_{{x}} ;;{% endif %}
    {% if dw %}
    BGE.S LR10 {{cr.idims}}.H skip_{{x}} ; LD.MULT R0 LR7 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
    {% else %}
    BGE.S LR10 {{cr.idims}}.H skip_{{x}} ;;
    SET LR12 LR8 ; SET LR11 CR0 ;;
    INC LR11 {{blocks}} ;;
tap_block_{{x}}:
    LD.MULT.CYCLIC LR12 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR7 {{cr.weights}} ;;
    {% endif %}
    {% for d in range(digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR5 {{ds}} ; INC LR7 1
    {% if not loop.last %}; LD.MULT R0 LR7 {{cr.weights}}{% elif not dw %}; INC LR12 1 ; DEC LR11 1 ; BLT.S CR1 LR11 tap_block_{{x}}{% endif %} ;;
    {% endfor %}
    B tap_next_{{x}} ;;
skip_{{x}}:
    INC LR7 {{digits * blocks}} ;;
tap_next_{{x}}:
    INC LR8 {{ib}} ; INC LR10 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR15 CR0 ; INC LR6 6 ;;
    DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;
    {% endfor %}
channel:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR13 CR0 ;;
    {% if dw %}
    SET LR14 CR0 ; SET LR12 LR6 ;;
    DEC LR12 6 ;;
channel_block:
    BLT.S LR12 {{cr.extra}}.L channel_block_ready ;;
    SUB LR12 LR12 {{cr.extra}}.L ; INC LR14 1 ; B channel_block ;;
channel_block_ready:
    {% endif %}
    {% set origin = padding * (in0_d3 + 1) * ib %}
    SET LR4 CR0 ; SET LR12 CR0 ;;
    {% if origin >= 255 %}
    INC LR12 {{origin // 255}} ;;
origin_step:
    DEC LR4 255 ; DEC LR12 1 ; BLT.S CR1 LR12 origin_step ;;
    {% endif %}
    {% if origin % 255 %}DEC LR4 {{origin % 255}} ;;{% endif %}
new_output_row:
    SET LR5 CR0 ; SET LR7 LR6 ; LD.MULT R0 LR6 {{cr.weights}} ;;
    {% for d in range(digits) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
    {% if not loop.last %}; INC LR7 1 ; LD.MULT R0 LR7 {{cr.weights}}{% endif %} ;;
    {% endfor %}
pixel:
    SET LR7 LR6 ; {{'ADD LR8 LR4 LR14' if dw else 'SET LR8 LR4'}} ; SET LR9 LR2 ;;
    INC LR7 {{digits}}{% if padding %} ; DEC LR9 {{padding}}{% endif %} ;;
    SET LR15 LR2 ;;
    {% if kh - padding - 1 > 0 %}INC LR15 {{kh - padding - 1}} ;;{% elif kh - padding - 1 < 0 %}DEC LR15 {{padding + 1 - kh}} ;;{% endif %}
ky:
    SET LR10 LR3 ;;
    {% if padding %}DEC LR10 {{padding}} ; BLT.S LR9 CR0 skip_ky ;;{% endif %}
    BGE.S LR9 {{cr.idims}}.L skip_ky ;;
    {% for x in range(kw) %}{{tap(x)}}{% endfor %}
    B next_ky ;;
skip_ky:
    INC LR7 {{kw * digits * blocks}} ; INC LR8 {{kw * ib}} ;;
next_ky:
    ADD LR8 LR8 {{cr.rowsteps}}.L ; INC LR9 1 ; BLT.S LR9 LR15 ky ;;
    INC LR5 1 ; INC LR3 {{stride}} ; INC LR4 {{stride * ib}} ;;
    BLT.S LR3 {{cr.odims}}.H check_full ;;
    SET LR3 CR0 ; INC LR2 {{stride}} ; ADD LR4 LR4 {{cr.rowsteps}}.H ;;
    INC LR13 1 ;;
    BGE.S LR2 {{cr.odims}}.L finish ;;
    BGE.S LR13 {{cr.group_limit}}.L finish ;;
check_full:
    BLT.S LR5 {{cr.group_limit}}.H pixel ;;
finish:
    {% if act_out0 == 'silu' %}
    SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR10 {{samples}} ; INC LR11 4 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ds}} {{sq}} {{cr.samples}} LR10 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.SUB ;;
    {% endif %}
    # Preserve the original sub-bin LUT average, now on the spatial lanes.
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR15 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    INC LR15 {{samples - 2}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; LD.MULT R0 LR11 {{cr.weights}} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}
        ; ACTIVATE.QUANTIZE generic {{ds}} {{sq}} {{cr.samples}} LR10 ;;
sample:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1
        ; ACTIVATE.QUANTIZE generic {{ds}} {{sq}} {{cr.samples}} LR10 ; BLT.S LR10 LR15 sample ;;
    INC LR11 1 ; SET LR10 CR0 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR15 sum ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD ;;
    {% if act_out0 == 'silu' %}
    INC LR10 2 ; ACTIVATE.QUANTIZE identity {{ds}} {{sq}} {{cr.samples}} LR10 ;;
    SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR10 {{samples}} ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    INC LR11 5 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.SUB.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{sq}} ; ACC.ADD ; ACTIVATE.QUANTIZE relu {{ds}} {{sq}} {{cr.samples}} LR10 ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    INC LR10 1 ; LD.MULT R0 LR10 {{cr.samples}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{sq}} ; ACC.ADD.FIRST ;;
    {% endif %}
    BGE.S LR5 {{cr.group_limit}}.H store_full ;;
    {% if tail and tail % 128 %}
    BGE.S LR2 {{cr.odims}}.L store_tail ;;
    {% endif %}
    ACTIVATE.QUANTIZE identity {{cr.ds_pair}}.H {{oq}} {{cr.out0}} LR1 ;;
    B stored ;;
store_full:
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    B stored ;;
    {% if tail and tail % 128 %}
store_tail:
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{oq}} {{cr.out0}} LR1 ;;
    {% endif %}
stored:
    INC LR1 1 ;;
    BGE.S LR2 {{cr.odims}}.L next_channel ;;
    BLT.S LR13 {{cr.group_limit}}.L new_output_row ;;
    SET LR13 CR0 ; B new_output_row ;;
next_channel:
    {% for i in range((run + 127)//128 - (tail + 127)//128 if tail else 0) %}
    ACTIVATE.QUANTIZE identity {{cr.tail}}.H {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
    {% endfor %}
    {% set weight_step = digits * (1 + kh * kw * blocks) %}
    {% for i in range((weight_step + 254) // 255) %}
    INC LR6 {{[255, weight_step - 255*i]|min}} ;;
    {% endfor %}
    BLT.S LR6 {{cr.weight_end}} channel ;;
    HALT ;;
