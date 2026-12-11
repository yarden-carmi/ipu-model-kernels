{% set dw = cin == groups == cout %}
{% set ib = (cin + 127) // 128 %}
{% set nb = 1 if dw else ib %}
{% set ow = out0_d3 %}
{% set pack = [2, [1, 128 // ow] | max] | min %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set step = ib * stride %}
{% set digits = 2 %}
{% set fine = dw and stride == 2 %}

{% macro shift(reg,n) %}
    {% for i in range((n|abs + 254)//255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{reg}} {{[255,n|abs-255*i]|min}} ;;
    {% endfor %}
{% endmacro %}

{% macro dot(x,b) %}
    {% set dx = x - padding %}
    {% set lo = [0, (stride-1-dx)//stride]|max %}
    {% set hi = [ow, (in0_d3-1-dx)//stride+1]|min %}
    {% set tag = x ~ '_' ~ b %}
    {% if hi > lo %}
    {% if ow <= 128 %}
    SET LR5 LR11 ; SET LR6 LR10 ; SET LR7 LR10 ;;
    {{shift('LR5',lo)}}
    {{shift('LR6',(lo*stride+dx)*ib+b)}}
    {{shift('LR7',(hi*stride+dx)*ib+b)}}
    {% else %}
    SET LR5 CR0 ; ADD LR6 LR10 LR12 ; ADD LR13 LR10 {{cr.input_width}} ;;
    {{shift('LR6', dx*ib+b)}}
    ADD LR7 LR6 {{cr.chunk_step}} ;;
    {% if dx < 0 %}
    {% for i in range(lo) %}
    BGE.S LR6 LR10 left_{{tag}} ;;
    INC LR6 {{step}} ; INC LR5 1 ;;
    {% endfor %}
left_{{tag}}:
    {% endif %}
    BLT.S LR7 LR13 right_{{tag}} ;;
    SET LR7 LR13 ;;
right_{{tag}}:
    BGE.S LR6 LR7 empty_{{tag}} ;;
    {% endif %}
    LD.MULT R0 LR8 {{cr.weights}} ; DEC LR5 1 ;;
    INC LR8 1 ; LD.MULT R1 LR8 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR6 {{cr.in0}} LR0 ; DEC LR7 {{step}} ;;
    BGE.S LR6 LR7 last_{{tag}} ;;
dot_{{tag}}:
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR5 {{ds}} ; INC LR5 1 ; INC LR6 {{step}} ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ds}} {{q}} ; AGG.SUM LR5 {{ds}} ; LD.MULT.CYCLIC LR6 {{cr.in0}} LR0 ; BLT.S LR6 LR7 dot_{{tag}} ;;
last_{{tag}}:
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR5 {{ds}} ; INC LR5 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ds}} {{q}} ; AGG.SUM LR5 {{ds}} ;;
    INC LR8 1 ;;
    {% if ow > 128 %}
    B end_{{tag}} ;;
empty_{{tag}}:
    INC LR8 2 ;;
end_{{tag}}:
    {% endif %}
    {% else %}
    INC LR8 2 ;;
    {% endif %}
{% endmacro %}

{# Remove the triangular interpolation error around zero on the fine sweep. #}
{% macro curve(store_ds) %}
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR6 4 ; INC LR7 128 ; ACTIVATE.QUANTIZE identity {{store_ds}} {{q}} {{cr.samples}} LR5 ;;
    LD.MULT.CYCLIC LR5 {{cr.samples}} LR0 ;;
    LD.MULT R0 LR6 {{cr.weights}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{store_ds}} {{q}} {{cr.samples}} LR5 ;;
    LD.MULT.CYCLIC LR5 {{cr.samples}} LR7 ;;
    INC LR6 1 ; LD.MULT R0 LR6 {{cr.weights}} ;;
    {% for j in range(2) %}
    MULT.RC.VE LR7 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR5 1 ; ACTIVATE.QUANTIZE relu {{store_ds}} {{q}} {{cr.samples}} LR5 ; INC LR6 1 ; LD.MULT R0 LR6 {{cr.weights}} ;;
    {% endfor %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR7 LR0 0 LR0 {{ds}} {{q}} ; ACC.SUB ;;
    LD.MULT.CYCLIC LR5 {{cr.samples}} LR7 ;;
    MULT.RC.VE LR7 LR0 0 LR0 {{ds}} {{q}} ; ACC.SUB ; DEC LR5 1 ; INC LR6 1 ; LD.MULT R0 LR6 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR5 {{cr.samples}} LR7 ;;
    MULT.RC.VE LR7 LR0 0 LR0 {{ds}} {{q}} ; ACC.ADD ;;
{% endmacro %}

{% macro activate(tag, store_ds, advance=true) %}
    SET LR5 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ;;
    INC LR6 1 ; LD.MULT R0 LR6 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{store_ds}} {{oq}} {{cr.samples}} LR5 ;;
    INC LR6 1 ; LD.MULT R0 LR6 {{cr.weights}} ;;
    {% if fine %}
    SET LR7 CR0 ;;
    {{shift('LR7',2047)}}
sample_{{tag}}:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR5 1 ; ACTIVATE.QUANTIZE generic {{store_ds}} {{oq}} {{cr.samples}} LR5 ;;
    BLT.S LR5 LR7 sample_{{tag}} ;;
    {% else %}
    {% for i in range(31) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR5 1 ; ACTIVATE.QUANTIZE generic {{store_ds}} {{oq}} {{cr.samples}} LR5 ;;
    {% endfor %}
    {% endif %}
    INC LR6 1 ; LD.MULT R0 LR6 {{cr.weights}} ; SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR5 {{cr.samples}} LR0 ;;
    {% if fine %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.samples}} LR0 ;;
sum_{{tag}}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.samples}} LR0 ;;
    BLT.S LR5 LR7 sum_{{tag}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ;;
    {% if act_out0 == 'silu' %}{{curve(store_ds)}}{% endif %}
    {% if advance %}INC LR1 1 ;{% endif %} ACTIVATE.QUANTIZE identity {{store_ds}} {{oq}} {{cr.out0}} LR1 ;;
    {% else %}
    {% for i in range(32) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; {% if not loop.last %}INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.samples}} LR0{% else %}{% if advance %}INC LR1 1 ;{% endif %} ACTIVATE.QUANTIZE identity {{store_ds}} {{oq}} {{cr.out0}} LR1{% endif %} ;;
    {% endfor %}
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR5 CR0 ;;
    INC LR2 {{9 if fine else 4}} ;;
    DEC LR1 1 ; DEC LR5 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR5 ; INC LR5 1 ;;
{% endfor %}
channel:
    SET LR3 LR14 ; SET LR4 CR0 ;;
{% for i in range(padding) %}
    SUB LR3 LR3 {{cr.input_width}} ; DEC LR4 1 ;;
{% endfor %}
row:
    SET LR12 CR0 ; SET LR11 CR0 ;;
chunk:
    SET LR8 LR2 ; LD.MULT R0 LR2 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT R0 LR8 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ;;
spatial_row:
    SET LR9 LR4 ; SET LR10 LR3 ; SET LR8 LR2 ;;
    INC LR8 2 ;;
ky:
    {% if padding %}BLT.S LR9 CR0 skip_ky ;;{% endif %}
    BGE.S LR9 {{cr.heights}}.H finish_spatial ;;
    {% for x in range(kw) %}
    {% for b in range(nb) %}
    {{dot(x,b)}}
    {% endfor %}
    {% endfor %}
    B next_ky ;;
skip_ky:
    INC LR8 {{kw*nb*digits}} ;;
next_ky:
    ADD LR10 LR10 {{cr.input_width}} ; INC LR9 1 ; SET LR13 LR4 ;;
    INC LR13 {{kh}} ;;
    BLT.S LR9 LR13 ky ;;
finish_spatial:
{% if ow > 128 %}
    ADD LR12 LR12 {{cr.chunk_step}} ; INC LR1 1 ; INC LR11 1 ;;
    BGE.S LR11 {{cr.out_width}}.H last_chunk ;;
    {{activate('chunk',ds,false)}}
    B chunk ;;
last_chunk:
{% endif %}
    {% for i in range(stride) %}ADD LR3 LR3 {{cr.input_width}} ;;{% endfor %}
    INC LR4 {{stride}} ;;
{% if out0_d2 % pack %}
    BGE.S LR4 {{cr.heights}}.L tail ;;
{% endif %}
{% if pack == 2 %}
    INC LR11 {{ow}} ;;
    BEQ LR11 {{cr.out_width}}.L spatial_row ;;
{% endif %}
    {{activate('full',cr.full ~ '.H',ow <= 128)}}
    BLT.S LR4 {{cr.heights}}.L row ;;
{% if out0_d2 % pack %}
    B next_channel ;;
tail:
    {% if pack == 2 %}BNE LR11 CR0 full_tail ;;{% endif %}
    {{activate('tail',cr.tail ~ '.L')}}
    B next_channel ;;
full_tail:
    {{activate('full_tail',cr.full ~ '.H')}}
{% endif %}
next_channel:
    INC LR2 {{2+kh*kw*nb*digits}} ;;
{% if dw and ib > 1 %}
    INC LR15 1 ; SET LR5 CR0 ;;
    INC LR5 128 ;;
    BLT.S LR15 LR5 next_in_block ;;
    INC LR14 1 ; SET LR15 CR0 ;;
next_in_block:
{% endif %}
    BLT.S LR2 {{cr.weight_end}} channel ;;
    HALT ;;
