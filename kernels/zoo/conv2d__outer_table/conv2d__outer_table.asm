{% set ib = (cin+127)//128 %}
{% set pitch = ib * in0_d3 %}
{% set nd = stride + 1 %}
{% set q = cr.qformats ~ '.L' %}
{% set oq = cr.qformats ~ '.H' %}
{% set ds = cr.config ~ '.L' %}
{% set sq = cr.config ~ '.H' %}
{% set samples = 2 %}

{# Each horizontal region has the same set of valid stencil columns. #}
{% macro region(x0, a, b, count) %}
    {% set used = 2 if stride == 2 and a == 0 and b == kw else nd %}
    SET LR13 CR0 ; SET LR15 CR0 ; SET LR9 LR6 ; LD.MULT R0 LR2 {{cr.weights}} ;;
    {% if count > 1 %}INC LR15 {{count-1}} ;{% endif %}
    {% set dx = (x0*stride-padding+a)*ib %}
    {% if dx %}INC LR9 {{dx}} ;{% endif %} NOP ;;
x_{{x0}}:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; ADD LR14 LR2 CR1 ; LD.MULT R0 LR14 {{cr.weights}} ; SET LR10 LR9 ; SET LR11 LR7 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; SET LR12 LR8 ;
    {% if a %}INC LR11 {{nd*a}} ;{% endif %}
    {% if nd == 3 %}LD.MULT R0 LR14 {{cr.weights}} ; INC LR14 1{% endif %} ;;
    {% for d in range(2, nd) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ;;
    {% endfor %}
    {% if b > a %}
    BLT.S LR12 CR0 activate_{{x0}} ;;
ky_{{x0}}:
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ;;
    {% for x in range(a,b) %}
    LD.MULT R0 LR11 {{cr.weights}} ;;
    {% for d in range(used-1) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    {% endfor %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ;
    {% if not loop.last %}
       INC LR11 {{1+nd-used}} ; INC LR10 {{ib}} ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR0
    {% else %}
       INC LR11 {{1+nd-used+nd*(kw-b+a)}} ; INC LR10 {{pitch-(b-a-1)*ib}} ; DEC LR12 1 ; BLT.S CR0 LR12 ky_{{x0}}
    {% endif %} ;;
    {% endfor %}
    {% endif %}
activate_{{x0}}:
    SET LR14 CR0 ; SET LR11 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
     {% for s in range(samples) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ds}} {{sq}} {{cr.samples}} LR14
      {% if s %}; INC LR14 1{% endif %}
       {% if loop.revindex == 2 %}; INC LR11 1 ; LD.MULT R1 LR11 {{cr.weights}}{% endif %}
       {% if loop.last %}; LD.MULT.CYCLIC LR0 {{cr.samples}} LR0 ; SET LR11 CR0{% endif %} ;;
    {% endfor %}
     {% for s in range(samples) %}
    MULT.RC.VE LR0 LR14 0 LR0 {{ds}} {{sq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
       {% if loop.first %}; INC LR14 {{129-samples}}{% endif %}
      {% if not loop.last %}; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{cr.samples}} LR0
      {% else %}; ADD LR1 LR1 {{cr.blocks}} ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1
      {% if count > 1 %}; INC LR9 {{stride*ib}} ; INC LR13 1 ; LD.MULT R0 LR2 {{cr.weights}} ; BLT.S LR13 LR15 x_{{x0}}{% endif %}{% endif %} ;;
    {% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR14 CR0 ; INC LR2 4 ;;
    DEC LR14 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR14 ; INC LR14 1 ;;
{% endfor %}
block:
    SUB LR1 LR3 {{cr.blocks}} ; SET LR4 LR3 ; SET LR5 CR0 ;;
{% if padding %}
    DEC LR4 {{pitch}} ; DEC LR5 {{padding}} ;;
    {% if padding == 2 %}DEC LR4 {{pitch}} ;;{% endif %}
{% endif %}
y:
    SET LR6 LR4 ; SET LR7 LR2 ; SET LR10 LR5 ;;
    INC LR7 {{nd}} ; SET LR8 CR0 ; BGE.S LR10 CR0 count_y ;;
clip_top:
    INC LR6 {{pitch}} ; INC LR7 {{nd*kw}} ; INC LR10 1 ;;
    BLT.S LR10 CR0 clip_top ;;
count_y:
    SET LR11 LR5 ; SUB LR8 LR5 LR10 ;;
    INC LR11 {{kh-1}} ;;
    BGE.S {{cr.limits}}.L LR11 y_counted ;;
    SET LR8 {{cr.limits}}.L ;;
    SUB LR8 LR8 LR10 ; B x_regions ;;
y_counted:
    INC LR8 {{kh-1}} ;;
x_regions:
{% for x in range(out0_d3) %}
    {% set a = [0,padding-x*stride]|max %}
    {% set b = [kw,in0_d3+padding-x*stride]|min %}
    {% if x == 0 or a != ([0,padding-(x-1)*stride]|max) or b != ([kw,in0_d3+padding-(x-1)*stride]|min) %}
        {% set end = namespace(n=x) %}
        {% for j in range(x,out0_d3) %}
            {% if a == ([0,padding-j*stride]|max) and b == ([kw,in0_d3+padding-j*stride]|min) %}{% set end.n = j+1 %}{% endif %}
        {% endfor %}
        {{region(x,a,b,end.n-x)}}
    {% endif %}
{% endfor %}
    {% if stride*pitch > 255 %}INC LR4 {{pitch}} ;;{% endif %}
    INC LR4 {{pitch if stride*pitch > 255 else stride*pitch}} ; INC LR5 {{stride}} ; BLT.S LR5 {{cr.limits}}.H y ;;
    INC LR3 1 ; INC LR2 {{nd*(1+kh*kw)}} ;;
    BLT.S LR3 {{cr.blocks}} block ;;
    HALT ;;
