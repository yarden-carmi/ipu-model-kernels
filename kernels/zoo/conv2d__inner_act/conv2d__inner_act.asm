{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set mask = cr.full ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set p = 2 if w <= 64 else 1 %}
{% set n = 3 * cin %}
{% set single = 32 < w <= 64 and cin >= 128 %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR14 CR0 ;;
    INC LR2 128 ;;
tile:
    {# Pack each vertical tap independently; retain zero scanlines at image edges. #}
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ; SET LR4 LR14 ; SET LR5 CR0 ;;
    DEC LR4 1 ; SET LR13 CR0 ;;
    SET LR15 CR0 ;;
    DEC LR5 1 ;;
    DEC LR15 1 ;;
    SET LR8 CR1 ;;
    INC LR8 1 ;;
pack_y:
{% for k in range(0,p*cin,255) %}INC LR15 {{[p*cin-k,255]|min}} ;;{% endfor %}
    SET LR6 LR4 ;;
pack_c:
    SET LR3 LR6 ; SET LR12 LR4 ;;
{% for j in range(p) %}
    {% if j == 0 %}BLT.S LR12 CR0 zero{{j}} ;;{% endif %}
    BLT.S {{ cr.end_y }} LR12 zero{{j}} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR1 ;;
    {% if p == 2 and j == 0 %}
    MULT.RC.VE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{full}} {{qi}} ; ACC.STRIDE 64 off on LR8 ; ACTIVATE.QUANTIZE identity {{cr.tail}}.H {{qi}} {{cr.staged}} LR5 ; INC LR5 1 ; B next{{j}} ;;
    {% else %}
    MULT.RC.VE LR1 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{tail}} {{qi}} {{cr.staged}} LR5 ; INC LR5 1 ; B next{{j}} ;;
    {% endif %}
zero{{j}}:
    MULT.RC.VE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{tail}} {{qi}} {{cr.staged}} LR5 ; INC LR5 1 ;;
next{{j}}:
    {% if not loop.last %}INC LR3 1 ; INC LR12 1 ;;{% endif %}
{% endfor %}
    INC LR6 {{h}} ; BLT.S LR5 LR15 pack_c ;;
    INC LR4 1 ; INC LR13 1 ; BLT.S CR1 LR13 pack_done ;;
    B pack_y ;;
pack_done:

    SET LR4 CR1 ; SET LR5 LR14 ; SET LR7 CR1 ;;
    SET LR8 LR1 ; SET LR9 LR1 ; SET LR10 LR1 ;;
    {% if p == 2 %}INC LR8 64 ; INC LR9 64 ; INC LR10 64 ;;{% endif %}
    DEC LR8 1 ; INC LR10 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ; ADD LR13 LR2 LR1 ;;
channel:
    LD.MULT.CYCLIC LR4 {{ cr.weights }} LR1 ; SET LR6 CR0 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR1 ; INC LR4 1 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR4 1 {% if p == 2 %}; DEC LR6 1{% endif %} ;;
{% if p == 2 %}
    INC LR6 1 ; LD.MULT.CYCLIC LR6 {{cr.staged}} LR1 ; INC.MODP2 LR8 LR2 9 ; INC.MODP2 LR9 LR2 9 ;;
    INC LR6 1 ; LD.MULT.CYCLIC LR6 {{cr.staged}} LR2 ; INC.MODP2 LR10 LR2 9 ;;
{% else %}
    LD.MULT.CYCLIC LR6 {{cr.staged}} LR1 ;;
{% endif %}
{% macro taps(nexta, nextb, branch) %}
{% for x in range(3) %}
{% for digit in range(1 if single else 2) %}
    MULT.RC.VE LR{{8+x}} LR11 0 {{['LR7','LR0','LR3'][x]}} {{ mask }} {{ qi }} ; ACC.ADD ; {{'INC LR11 1' if single else ('INC LR11 128' if digit else 'DEC LR11 127')}}
    {%- if p == 2 and digit == 0 and (not single or x == 0) %}; INC.MODP2 LR{{8+x}} LR2 9{% endif %}
    {%- if single and x < 2 %}; INC.MODP2 LR{{9+x}} LR2 9{% endif %}
    {%- if loop.last and (x == 2 or (p == 2 and x == 1)) %}; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{cr.staged}} {{nexta if x == 1 else nextb}}{% endif %}
    {%- if x == 2 and loop.last and branch %}; BLT.S LR11 LR12 {{branch}}{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
{% macro panel(count, tag) %}
    LD.MULT R0 LR4 {{ cr.weights }} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR4 1 ; INC LR12 {{3*(count - count%2 if p == 2 and count > 1 else count)-(2 if single else 1)}} ; {{'DEC LR11 1' if single else 'INC LR11 127 ; LD.MULT R1 LR4 ' ~ cr.weights}} ;;
{% if not single %}INC LR4 1 ;;{% endif %}
mac_{{tag}}:
{% if p == 1 %}
    {{taps('LR1','LR1','mac_' ~ tag)}}
{% else %}
    {% if count >= 2 %}
    {{taps('LR13','LR0','')}}
    {{taps('LR1','LR2','mac_' ~ tag)}}
    {% endif %}
    {% if count % 2 %}{{taps('LR13','LR0','')}}{% endif %}
{% endif %}
{% endmacro %}
{% if n >= 42 %}
    SET LR15 CR0 ;;
panels:
    {{panel(42,'full')}}
    INC LR15 1 ; BLT.S LR15 {{cr.panel_end}} panels ;;
{% endif %}
{% if n % 42 %}{{panel(n%42,'tail')}}{% endif %}
    ACTIVATE.QUANTIZE {{act_out0}} {{tail}} {{qo}} {{cr.out0}} LR5 ;;
{% if p > 1 %}
    DEC LR6 1 ;;
    {% if n % 2 == 0 %}INC.MODP2 LR8 LR2 9 ; INC.MODP2 LR9 LR2 9 ; INC.MODP2 LR10 LR2 9 ;;{% endif %}
    BEQ LR14 {{cr.end_y}} stored ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.STRIDE 64 off on LR0 ; ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.H {{qo}} {{cr.staged}} LR6 ; SET LR15 LR5 ;;
    LD.MULT.CYCLIC LR6 {{cr.staged}} LR1 ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{full}} {{qo}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{cr.weights}} LR2 ; INC LR15 1 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0}} {{tail}} {{qo}} {{cr.out0}} LR15 ;;
stored:
{% endif %}
    INC LR5 {{h}} ; BLT.S LR4 {{cr.weight_end}} channel ;;
    INC LR14 {{p}} ;;
    BGE.S {{cr.end_y}} LR14 tile ;;
    HALT ;;
