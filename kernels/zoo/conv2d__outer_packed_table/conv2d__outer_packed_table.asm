{% set ip = 9 if in0_d2 == 14 else 1 %}
{% set op = 9 if out0_d3 == 14 else 1 %}
{% set pitch = (in0_d2 + 127) // 128 %}
{% set xp = (ip + kw + ip - 2) // ip %}
{% set vp = [2, pitch]|min %}
{% set compact = in0_d2 <= 8 and out0_d2 <= 8 %}
{% set iq, oq = cr.tensor_qf ~ '.L', cr.tensor_qf ~ '.H' %}
{% set ds = cr.data_sizes ~ '.L' %}
{% set samples = 64 if act_out0 == 'hardswish' and in0_d2 <= 64 else 16 %}
{% macro offset(dst, src, n) %}
    SET LR15 {{src}} ;;
{% for k in range(27) %}
{% if (n // (2 ** k)) % 2 %} ADD {{dst}} {{dst}} LR15 ;; {% endif %}
{% if 2 ** (k + 1) <= n %} ADD LR15 LR15 LR15 ;; {% endif %}
{% endfor %}
{% endmacro %}

{% macro start_y() %}
    SET LR5 CR0 ; SET LR8 CR0 ; SET LR12 CR0 ;;
{% if padding %}DEC LR8 {{(0 - ((0 - padding) // ip)) * pitch}} ;;{% endif %}
{% if (-padding) % ip %}INC LR12 {{(-padding) % ip}} ;;{% endif %}
{% if not compact and pitch == 1 %}
    SET LR13 LR2 ;; INC LR13 4 ;;
    {{offset('LR13', 'LR4', ip * (cin // groups) * xp * vp * 4)}}
{% endif %}
{% endmacro %}

{% macro tap(x, v, bound) %}
    SET LR15 LR8 ;;
    {% if x %}INC LR15 {{x * pitch}} ;;{% endif %}
    BLT.S LR15 CR0 skip_{{x}}_{{v}} ;;
    BGE.S LR15 {{cr.plane}} skip_{{x}}_{{v}} ;;
{% if not compact and pitch > 1 %}
    ADD LR15 LR15 LR14 ;;
    {% if v %}INC LR15 {{v}} ;;{% endif %}
    {% if v %}BGE.S LR14 LR13 skip_{{x}}_{{v}} ;;{% endif %}
{% endif %}
    ADD LR15 LR15 LR10 ; LD.MULT R0 LR15 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR9 {{cr.weights}} LR0 ;;
{% for d in range(4) %}
    MULT.RC.VV {{'LR14' if compact else 'LR0'}} R0 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR6 {{bound}}
    ; INC LR9 1 {% if not loop.last %}; LD.MULT.CYCLIC LR9 {{cr.weights}} LR0{% else %}; B next_{{x}}_{{v}}{% endif %} ;;
{% endfor %}
skip_{{x}}_{{v}}:
    INC LR9 4 ;;
next_{{x}}_{{v}}:
{% endmacro %}

{# Retain the seed's centered sub-bin LUT sweep. #}
{% macro activate(tag, active) %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.MAX ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}
        ; ACTIVATE.QUANTIZE generic {{active}} {{oq}} {{cr.samples}} LR0 ; INC LR12 {{samples-2}} ;;
sample_{{tag}}:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR10 1
        ; ACTIVATE.QUANTIZE generic {{active}} {{oq}} {{cr.samples}} LR10 ; BLT.S LR10 LR12 sample_{{tag}} ;;
    INC LR11 1 ; SET LR10 CR0 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum_{{tag}}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR12 sum_{{tag}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR7 CR0 ; SET LR15 CR0 ;;
    DEC LR15 1 ; INC LR2 5 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;
{% endfor %}
channel:
    SET LR4 CR0 ;;
new_y:
    {{start_y()}}
new_output:
    SET LR6 CR0 ; SET LR9 LR2 ; LD.MULT R0 LR9 {{cr.weights}} ;;
{% for d in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
    ; INC LR9 1 {% if not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
{% endfor %}
pixel:
{% if not compact and pitch == 1 %}
    SET LR9 LR13 ; SET LR10 LR3 ; SET LR11 CR0 ;;
{% else %}
    SET LR9 LR2 ; SET LR10 LR3 ; SET LR11 CR0 ;;
    INC LR9 4 ; SET LR14 CR0 ;;
{% endif %}
{% if compact %}
    {{offset('LR14', 'LR4', 16)}}
{% else %}
    {% if ip > 1 %}{{offset('LR9', 'LR12', (cin // groups) * xp * vp * 4)}}{% endif %}
    {% if pitch > 1 %}
    {{offset('LR9', 'LR4', ip * (cin // groups) * xp * vp * 4)}}
    SET LR15 LR4 ; SET LR13 CR0 ;;
    {% if stride == 2 %}ADD LR15 LR15 LR15 ;;{% endif %}
    {% if padding %}DEC LR15 {{padding}} ;;{% endif %}
    INC LR13 128 ;;
y_chunk:
    BLT.S LR15 LR13 y_chunk_ready ;;
    INC LR14 1 ; DEC LR15 128 ; B y_chunk ;;
y_chunk_ready:
    SET LR13 CR0 ; INC LR13 {{pitch - 1}} ;;
    {% endif %}
{% endif %}
input_channel:
{% for x in range(xp) %}
    {% for v in range(vp) %}{{tap(x, v, cr.data_sizes ~ ('.H' if compact else '.L'))}}{% endfor %}
{% endfor %}
    ADD LR10 LR10 {{cr.plane}} ; INC LR11 1 ;;
    BLT.S LR11 {{cr.counts}}.L input_channel ;;
    INC LR5 1 ; INC LR6 1 ;;
    BGE.S LR5 {{cr.output_dims}}.H end_x ;;
{% if ip == 1 %}
    INC LR8 {{stride * pitch}} ;;
{% else %}
    INC LR12 {{stride}} ; SET LR15 CR0 ;;
    INC LR15 {{ip}} ;;
    BLT.S LR12 LR15 x_ready ;;
    DEC LR12 {{ip}} ; INC LR8 {{pitch}} ;;
x_ready:
{% endif %}
{% if out0_d3 > 128 %}
    SET LR15 CR0 ;; INC LR15 128 ;;
    BLT.S LR6 LR15 pixel ;;
    {{activate('full', ds)}}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; B new_output ;;
{% else %}
    B pixel ;;
{% endif %}
end_x:
    INC LR4 1 ;;
{% if op > 1 %}
    BGE.S LR4 {{cr.output_dims}}.L last ;;
    SET LR15 CR0 ;; INC LR15 {{op * out0_d3}} ;;
    BGE.S LR6 LR15 regular ;;
    {{start_y()}}
    B pixel ;;
last:
    {{activate('last', cr.tails ~ '.H')}}
    ACTIVATE.QUANTIZE identity {{cr.tails}}.H {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; B next_channel ;;
regular:
{% endif %}
    {{activate('row', cr.tails ~ '.L')}}
    ACTIVATE.QUANTIZE identity {{cr.tails}}.L {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; BLT.S LR4 {{cr.output_dims}}.L new_y ;;
next_channel:
    INC LR7 1 ; ADD LR2 LR2 {{cr.record}} ;;
    BLT.S LR7 {{cr.counts}}.H channel ;;
    SET LR7 CR0 ;;
    {{offset('LR3', cr.plane, cin // groups)}}
    BLT.S LR3 {{cr.input_total}} channel ;;
    HALT ;;
