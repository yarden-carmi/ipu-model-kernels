{% set ic = (cin + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set packed = stride == 1 and cout <= 64 %}
{% set dot = stride == 1 and not packed %}
{% set digits = 1 if packed else (2 if dot else 3) %}

{# Reuse each input pixel across its tap. Stream coefficient rows one word
   ahead, either as output vectors or as per-channel dot products. #}
{% macro product(advance=false) %}
{% if dot %}
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; AGG.SUM LR10 {{full}} ; INC LR9 1{% if advance %} ; INC LR10 1{% endif %}
{% else %}
    MULT.RC.VE LR0 LR10 0 LR0 {{full}} {{q}} ; ACC.ADD ; INC LR9 1{% if advance %} ; INC LR10 1{% endif %}
{% endif %}
{% endmacro %}
{% macro coeff() %}{{ 'LD.MULT R0 LR9 ' ~ cr.weights if dot else 'LD.MULT.CYCLIC LR9 ' ~ cr.weights ~ ' LR0' }}{% endmacro %}
{% macro tap(x) %}
    BLT.S LR11 CR0 skip_{{x}} ;;
    BGE.S LR11 {{cr.horizontal}}.L skip_{{x}} ;;
{% for c in range(ic) %}
{% set n = [128, cout]|min if dot else [128, cin - 128*c]|min %}
{% set bound = n - (3 if digits == 1 else 2) %}
    SET LR10 CR0 ; SET LR13 CR0 ; {% if dot %}LD.MULT.CYCLIC LR12 {{cr.in0}} LR0{% else %}LD.MULT R0 LR12 {{cr.in0}}{% endif %} ;;
    DEC LR10 1 ; {{coeff()}}{% if bound < 0 %} ; DEC LR13 {{-bound}}{% elif bound > 0 %} ; INC LR13 {{bound}}{% endif %} ;;
{% if n > 1 %}
ci_{{x}}_{{c}}:
{% for d in range(digits) %}
    {{product(d == 0)}} ; {{coeff()}}{% if loop.last %} ; BLT.S LR10 LR13 ci_{{x}}_{{c}}{% endif %} ;;
{% endfor %}
{% endif %}
{% for d in range(digits) %}
    {{product(d == 0)}}{% if not loop.last %} ; {{coeff()}}{% else %} ; INC LR12 1{% endif %} ;;
{% endfor %}
{% endfor %}
    B next_{{x}} ; INC LR11 1 ;;
skip_{{x}}:
    ADD LR9 LR9 {{cr.horizontal}}.H ; INC LR11 1 ; INC LR12 {{ic}} ;;
next_{{x}}:
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ;;
    SUB LR1 LR0 CR1 ; SET LR4 CR0 ; SET LR6 CR0 ;;
{% if packed %}
    SET LR15 CR0 ;;
    INC LR15 64 ;;
{% endif %}
{% for p in range(padding) %}
    SUB LR6 LR6 {{cr.pitches}}.L ; DEC LR4 1 ;;
{% endfor %}
{% if padding %}DEC LR6 {{padding*ic}} ;;{% endif %}
row:
    SET LR5 CR0 ;;
{% if padding %}    DEC LR5 {{padding}} ;;{% endif %}
pixel:
    SET LR7 LR4 ; SET LR8 LR6 ; SET LR9 LR2 ; LD.MULT.CYCLIC LR2 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.weights}} LR0 ; SET LR14 LR4 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD ; INC LR9 1{% if kh > 1 %} ; INC LR14 {{kh-1}}{% endif %} ;;
ky:
    BLT.S LR7 CR0 skip_y ; SET LR11 LR5 ; SET LR12 LR8 ;;
    BGE.S LR7 {{cr.vertical}}.L skip_y ;;
{% for x in range(kw) %}{{tap(x)}}{% endfor %}
    B next_y ;;
skip_y:
    ADD LR9 LR9 LR3 ;;
next_y:
{% if kh > 1 %}
    INC LR7 1 ; ADD LR8 LR8 {{cr.pitches}}.L ; BLT.S LR7 LR14 ky ;;
{% endif %}
{% if packed %}
    {# The upper half holds the amplified residual. Reload only to bring
       that half onto the lower lanes; the main sum stays FP32 in R_ACC. #}
    ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.partial}} LR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.partial}} LR0 ;;
{% endif %}
    {% if packed %}MULT.RC.VE LR15 {{cr.unscale}} 0 LR0 {{full}} {{q}} ; ACC.ADD ;{% endif %} ACTIVATE.QUANTIZE {{act_out0}} {{cr.full}}.{{'H' if packed else 'L'}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR5 {{stride}} ; INC LR6 {{stride*ic}} ; BLT.S LR5 {{cr.xend}} pixel ;;
    ADD LR6 LR6 {{cr.rowfix}} ; INC LR4 {{stride}} ; BLT.S LR4 {{cr.yend}} row ;;
    HALT ;;
