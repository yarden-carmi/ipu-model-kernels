{% set p = in0_d2 * in0_d3 %}
{% set ow = out0_d2 %}
{% set oh = out0_d1 %}
{% set period = 7 %}
{% set ds = cr.valid ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro step(reg, n) %}
{% if n > 0 %}INC {{ reg }} {{ n }}{% else %}DEC {{ reg }} {{ -n }}{% endif %}
{%- endmacro %}
{% macro init(reg, n) %}
    SET {{ reg }} CR0 ;;
    {% if n > 0 %}
    {% for i in range(n//255) %}INC {{ reg }} 255 ;;{% endfor %}
    {% if n % 255 %}INC {{ reg }} {{ n % 255 }} ;;{% endif %}
    {% elif n < 0 %}{{ step(reg, n) }} ;;{% endif %}
{% endmacro %}
{% macro vmax(idx, mask, first=false) %}
    MULT.RC.VE {{ idx }} CR1 0 {{ mask }} {{ ds }} {{ q }} ; ACC.MAX{% if first %}.FIRST{% endif %}
{%- endmacro %}
{# A shift of d image rows advances d*w positions in the merge view.
   Split r at tap wrap points so every tap has a fixed lane displacement. #}
    SET LR15 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    {{ init('LR11', -1) }}
    {{ init('LR12', -2) }}
    {{ init('LR13', 1) }}
    {{ init('LR14', 2) }}
{% set shifts = range(-padding, k-padding) %}
{% set cuts = [] %}
{% for d in shifts %}{% set _ = cuts.append(((-d*w) % p + p) % p) %}{% endfor %}
{% set cuts = (cuts | unique | sort | list) + [p] %}
{% set ix = ['LR12','LR11','LR15','LR13','LR14'] %}
{% for start in cuts[:-1] %}
    {% set end = cuts[loop.index] %}
    {% for d in shifts %}
    {{ init('LR' ~ loop.index0, ((start+d*w) % p + p) % p - 1) }}
    {% endfor %}
    {{ init('LR10', end-1) }}
v_{{ loop.index0 }}:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR15 ; INC LR0 1 ;;
    {% for d in shifts %}
        {% set pos = start+d*w %}
        {% set lane = (pos-((pos % p + p) % p))//p %}
    {{ vmax(ix[lane+2], ix[2-lane], loop.first) }}{% if not loop.last %} ; LD.MULT.CYCLIC LR{{ loop.index }} {{ cr.in0 }} LR15 ; INC LR{{ loop.index }} 1{% endif %} ;;
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.vertical }} LR9 ;;
    INC LR9 1 ; BLT.S LR9 LR10 v_{{ loop.index0 }} ;;
{% endfor %}

{# Radius-one horizontal maxima shared by every y phase. Only interior
   centers are consumed, so no center can cross the physical plane seam. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR1 ;;
    DEC LR0 1 ; SET LR9 CR1 ;;
    {{ init('LR10', p-1) }}
    LD.MULT.CYCLIC LR0 {{ cr.vertical }} LR15 ; INC LR0 1 ;;
radius1:
    {{ vmax('LR15', 'LR15', true) }} ; LD.MULT.CYCLIC LR1 {{ cr.vertical }} LR15 ; INC LR1 1 ;;
    {{ vmax('LR15', 'LR15') }} ; LD.MULT.CYCLIC LR2 {{ cr.vertical }} LR15 ; INC LR2 1 ;;
    {{ vmax('LR15', 'LR15') }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.radius1 }} LR9 ;;
    INC LR9 1 ; LD.MULT.CYCLIC LR0 {{ cr.vertical }} LR15 ; INC LR0 1 ; BLT.S LR9 LR10 radius1 ;;

{# Scan the seven possible y phases. Horizontal neighbors are clipped in x,
   then their packed row and lane displacement are computed independently. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    {{ init('LR6', period) }}
    {{ init('LR7', ow-1) }}
    {{ init('LR4', padding) }}
    {{ init('LR12', ow-(k-padding-1)) }}
    {{ init('LR13', p-(k-padding-1)) }}
    {{ init('LR14', ow) }}
h_phase:
    SET LR2 CR0 ; SET LR3 LR1 ;;
h_pixel:
    BLT.S LR2 LR4 h_edge ;;
    BGE.S LR2 LR12 h_edge ;;
    BLT.S LR3 LR4 h_edge ;;
    BGE.S LR3 LR13 h_edge ;;
    SET LR10 LR3 ;;
    DEC LR10 3 ; LD.MULT.CYCLIC LR10 {{ cr.radius1 }} LR15 ;;
    {% for tap in range(3) %}
    {{ vmax('LR15', 'LR15', loop.first) }}{% if not loop.last %} ; INC LR10 3 ; LD.MULT.CYCLIC LR10 {{ cr.radius1 }} LR15{% else %} ; BEQ LR15 LR15 h_store{% endif %} ;;
    {% endfor %}
h_edge:
    SET LR8 LR2 ; SET LR9 LR2 ;;
    DEC LR8 {{ padding }} ; INC LR9 {{ k-padding-1 }} ;;
    BGE.S LR8 LR15 h_lo ;;
    SET LR8 CR0 ;;
h_lo:
    BGE.S LR7 LR9 h_hi ;;
    SET LR9 LR7 ;;
h_hi:
    SUB LR10 LR3 LR2 ; SUB LR9 LR9 LR8 ;;
    ADD LR10 LR10 LR8 ; SET LR11 CR0 ;;
    BGE.S LR10 LR15 h_start_nonnegative ;;
    ADD LR10 LR10 {{ cr.plane }} ; DEC LR11 1 ; BEQ LR15 LR15 h_load ;;
h_start_nonnegative:
    BLT.S LR10 {{ cr.plane }} h_load ;;
    SUB LR10 LR10 {{ cr.plane }} ; INC LR11 1 ;;
h_load:
    LD.MULT.CYCLIC LR10 {{ cr.vertical }} LR15 ;;
    {{ vmax('LR11', 'LR15', true) }} ;;
    BEQ LR9 LR15 h_store ;;
h_next:
    INC LR10 1 ; DEC LR9 1 ;;
    BLT.S LR10 {{ cr.plane }} h_tap ;;
    SET LR10 CR0 ; INC LR11 1 ;;
h_tap:
    LD.MULT.CYCLIC LR10 {{ cr.vertical }} LR15 ;;
    {{ vmax('LR11', 'LR15') }} ; BNE LR9 LR15 h_next ;;
h_store:
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.pooled }} LR0 ; INC LR3 1 ;;
    INC LR0 1 ; BGE.S LR2 LR7 h_phase_end ;;
    INC LR2 1 ; BLT.S LR3 {{ cr.plane }} h_pixel ;;
    SET LR3 CR0 ; BEQ LR15 LR15 h_pixel ;;
h_phase_end:
    ADD LR1 LR1 LR14 ; INC LR5 1 ;;
    BGE.S LR5 LR6 scatter_init ;;
    BLT.S LR1 {{ cr.plane }} h_phase ;;
    SUB LR1 LR1 {{ cr.plane }} ; BEQ LR15 LR15 h_phase ;;

{# Gather batches of eight y positions. A phase crosses the packed row
   halfway across x, so its source parity changes there. #}
scatter_init:
    SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
    {{ init('LR6', p % w) }}
scatter_x:
{% for tile in range((oh+127)//128) %}
    SET LR7 LR4 ;;
    {% for phase in range(period) %}
    {% set t0 = (128*tile-phase+period-1)//period %}
    {% set t1 = (128*tile+128-phase+period-1)//period %}
    {% set t1 = [t1,(oh-phase+period-1)//period] | min %}
    {% set parity = (phase*w)//p %}
    LD.MULT R0 LR7 {{ cr.pooled }} ; SET LR0 {{ cr.src_lo }} ; SET LR1 {{ cr.src_hi }} ;;
    SET LR2 {{ cr.dst_lo }} ; SET LR3 {{ cr.dst_hi }} ;;
    {% if (phase*w+w-1)//p != parity %}
    BLT.S LR4 LR6 even_{{ tile }}_{{ phase }} ;;
    ADDBI LRD0 1 ;;
even_{{ tile }}_{{ phase }}:
    {% endif %}
    {% set blocks = [t0,t1-8] if t1-t0 <=16 else [t0,t0+8,t1-8] %}
    {% for t in blocks %}
    {% set sd = 2*t+parity if loop.first else 2*(t-blocks[loop.index0-1]) %}
    {% set dd = period*t+phase-128*tile if loop.first else period*(t-blocks[loop.index0-1]) %}
    {% if sd %}ADDBI LRD0 {{ sd }} ; {% endif %}{% if dd %}ADDBI LRD2 {{ dd }} ; {% endif %}MULT.VE LR15 CR1 0 LR15 {{ ds }} {{ q }} ; ACC.RESHAPE LRD0 LRD2 0 {% if loop.last %}; INC LR7 {{ ow }}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act }} {{ cr.full }}.{{ 'H' if (tile+1)*128 > oh else 'L' }} {{ qo }} {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endfor %}
    INC LR4 1 ;;
    BLT.S LR4 LR14 scatter_x ;;
    HALT ;;
