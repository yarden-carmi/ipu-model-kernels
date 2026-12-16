{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro mac(extra='') %}
 MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 {{ extra }} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
{% for i in range(5) %}
 {% if i %}INC LR0 1 ;{% endif %} LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% endfor %}
 SET LR0 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
 SET LR4 CR0 ;;
group:
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
tile:
 LD.MULT R0 LR5 {{ cr.b }} ;;
{% for i in range(3) %}
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD{{ '.FIRST' if i == 0 else '' }} ; INC LR5 1 {% if not loop.last %}; LD.MULT R0 LR5 {{ cr.b }}{% endif %} ;;
{% endfor %}
 SET LR11 LR2 ; SET LR7 CR0 ; SET LR8 LR4 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
 LD.MULT R0 LR11 {{ cr.in0 }} ;;
tap:
{% if k % 16 == 0 %}
{% for tap_index in range(16) %}
 {% for part in range(2) %}{{ mac() }}{% endfor %}
 {{ mac('; INC LR7 1 ; INC.MODP2 LR8 CR1 7') }}
{% endfor %}
{% else %}
 {% for part in range(2) %}{{ mac() }}{% endfor %}
 {{ mac('; INC LR7 1 ; INC.MODP2 LR8 CR1 7') }}
{% endif %}
 BEQ LR7 {{ cr.tap_count }}.L end_tap ;;
 BNE LR8 CR0 tap ;;
 INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ; B tap ;;
end_tap:
 LD.MULT R0 LR0 {{ cr.guard }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
 INC LR9 1 ; BLT.S LR9 {{ cr.tiles }}.L full_store ;;
 ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ oq }} {{ cr.out0 }} LR3 ; B stored ;;
full_store:
 ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.out0 }} LR3 ;;
stored:
 INC LR3 1 ; BLT.S LR9 {{ cr.tiles }}.L tile ;;
{% if k // 128 %} INC LR2 {{ k // 128 }} ;; {% endif %}
{% if k % 128 %}
 INC LR4 {{ k % 128 }} ;;
 SET LR12 CR0 ;; INC LR12 128 ;;
 BLT.S LR4 LR12 no_carry ;;
 DEC LR4 128 ; INC LR2 1 ;;
no_carry:
{% endif %}
 INC LR14 1 ; INC LR10 1 ;;
 SET LR12 CR0 ;; INC LR12 16 ;;
 BNE LR14 LR12 next ;;
 SET LR14 CR0 ;;
{% if (16*k)%128 %} INC LR2 1 ; SET LR4 CR0 ;; {% endif %}
next:
 BLT.S LR10 {{ cr.groups }} group ;;
 HALT ;;
