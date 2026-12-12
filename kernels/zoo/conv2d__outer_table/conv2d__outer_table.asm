{% set nd = 3 if stride == 2 else 2 %}
{% set ib = (cin+127)//128 %}
{% set q = cr.qformats ~ '.L' %}
{% set oq = cr.qformats ~ '.H' %}
{% set ds = cr.config ~ '.L' %}
{% set sq = cr.config ~ '.H' %}
{% set samples = 4 %}
{% macro tap(x) %}
    LD.MULT R0 LR7 {{cr.weights}} ; INC LR7 1
{% if x < padding %}
    ; BLT.S LR10 CR0 skip_x{{x}}
{% else %}
    ; BGE.S LR10 {{cr.width}} skip_x{{x}}
{% endif %}
    ;;
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
{% for d in range(nd-1) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; LD.MULT R0 LR7 {{cr.weights}} ; INC LR7 1 ;;
{% endfor %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR8 {{ib}} ; INC LR10 1 ;;
{% if x != kw-1 %}end_x{{x}}:{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR15 CR0 ;;
    INC LR2 4 ; DEC LR1 {{ib}} ; DEC LR15 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;
{% endfor %}
block:
    SET LR5 LR3 ; SET LR6 CR0 ;;
y:
    SET LR11 CR0 ;;
x:
    SET LR8 LR5 ; SET LR9 LR6 ; SET LR7 LR2 ; LD.MULT R0 LR2 {{cr.weights}} ;;
{% for d in range(nd) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} {% if not loop.last %}; INC LR7 1 ; LD.MULT R0 LR7 {{cr.weights}}{% endif %} ;;
{% endfor %}
    SET LR12 CR0 ;;
{% if padding %}
    DEC LR9 {{padding}} ; DEC LR8 {{padding*(in0_d3+1)*ib}} ;;
{% endif %}
ky:
    BLT.S LR9 CR0 skip_ky ;;
    BGE.S LR9 {{cr.limits}}.L activate ; SET LR10 LR11 ;;
{% if padding %}
    DEC LR10 {{padding}} ;;
{% endif %}
{% for i in range(kw) %}{{tap(i)}}{% endfor %}
next_ky:
    ADD LR8 LR8 {{cr.steps}}.L ; INC LR9 1 ; INC LR12 1 ; BLT.S LR12 {{cr.kh_count}} ky ;;
activate:
    SET LR10 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR12 1 ; LD.MULT R0 LR12 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR12 1 ; LD.MULT R0 LR12 {{cr.weights}} ;;
{% for i in range(samples) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ds}} {{sq}} {{cr.samples}} LR10
    {% if i>0 %}; INC LR10 1{% endif %}{% if loop.last %}; INC LR12 1 ; LD.MULT R0 LR12 {{cr.weights}}{% endif %} ;;
{% endfor %}
    SET LR10 CR0 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
{% for i in range(samples) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD{{'.FIRST' if i==0 else ''}}
    {% if not loop.last %}; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ; ADD LR1 LR1 {{cr.blocks}} ; INC LR5 {{stride*ib}} ; INC LR11 {{stride}} ; BLT.S LR11 {{cr.pixel_end}} x ;;
    ADD LR5 LR5 {{cr.steps}}.H ; INC LR6 {{stride}} ; BLT.S LR6 {{cr.limits}}.H y ;;
    INC LR3 1 ; INC LR2 {{nd*(1+kh*kw)}} ;;
    SUB LR1 LR3 {{cr.blocks}} ; BLT.S LR3 {{cr.blocks}} block ;;
    HALT ;;
skip_ky:
    INC LR7 {{kw*nd}} ; INC LR8 {{kw*ib}} ; B next_ky ;;
{% for i in range(kw) %}
skip_x{{i}}:
    INC LR7 {{nd-1}} ; INC LR8 {{ib}} ; INC LR10 1 ; B {{'next_ky' if loop.last else 'end_x' ~ i}} ;;
{% endfor %}
