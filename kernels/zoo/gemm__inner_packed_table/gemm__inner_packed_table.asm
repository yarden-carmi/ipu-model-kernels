{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set compact = in0_d3 >= 24 and k <= 32 %}
{% macro mac(op='ACC.ADD', extra='') %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; {{ op }} {{ extra }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR15 CR0 ;;
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
{% if act_out0 == 'hardswish' %}
    SET LR1 CR0 ;; INC LR1 3 ;; LD.MULT R0 LR1 {{ cr.neg }} ;;
    SET LR1 LR10 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
{% endif %}
pixel:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 1 ; DEC LR6 1 ;;
tile:
    LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; INC LR5 1 ; SET LR11 LR9 ;;
{% for i in range(3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} ; {% if not loop.last %}LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; INC LR5 1{% else %}LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR7 CR0{% endif %} ;;
{% endfor %}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
{% if compact %}
    ADD LR11 LR11 {{ cr.pitch }} ;;
{% for t in range(k) %}
{% if not loop.last %}
{% if t % 3 == 1 %}
    {{ mac(extra='; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0 ; INC LR6 1') }}
{% endif %}
    {{ mac(extra='; LD.MULT R0 LR11 ' ~ cr.in0) }}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 {{ 1 if t % 3 == 1 else 2 }} ; ADD LR11 LR11 {{ cr.pitch }} ;;
{% else %}
{% if t % 3 == 1 %}
    {{ mac(extra='; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0 ; INC LR6 1') }}
{% endif %}
    {{ mac(extra='; INC LR6 1' if t % 3 != 1 else '') }}
{% endif %}
{% endfor %}
{% else %}
{% for i in range((k + 253)//255) %}
    DEC LR7 {{ [255, k - 1 - 255*i]|min }} ;;
{% endfor %}
tap:
    {{ mac(extra='; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0 ; INC LR6 1 ; ADD LR11 LR11 ' ~ cr.pitch) }}
    {{ mac(extra='; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0 ; INC LR6 1 ; INC LR7 1' ~ (' ; BEQ LR7 CR0 final_tap' if k > 1 else '')) }}
{% if k > 1 %}
    {{ mac(extra='; LD.MULT R0 LR11 ' ~ cr.in0) }}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ; B tap ;;
final_tap:
{% endif %}
    {{ mac() }}
{% endif %}
activate:
{% if act_out0 == 'hardswish' %}
    SET LR1 LR10 ;; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
    SET LR4 CR0 ; SET LR1 CR0 ;; INC LR4 5 ;; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; DEC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
    SET LR7 LR10 ;; DEC LR7 2 ;;
sample:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ; BLT.S LR1 LR7 sample ;;
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    SET LR1 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
sum_samples:
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; BLT.S LR1 LR7 sum_samples ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ;;
    SET LR1 LR10 ;; INC LR1 2 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
    DEC LR1 1 ; SET LR4 CR0 ;; LD.MULT R0 LR1 {{ cr.tmp }} ; INC LR4 6 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; INC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; INC LR4 2 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD ; DEC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; INC LR4 9 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.neg }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% else %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    SET LR4 CR0 ;; INC LR4 3 ;; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% endif %}
{% set fn = 'identity' if act_out0 == 'hardswish' else 'generic' %}
{% if n > 128 %}
    BEQ LR6 {{ cr.weight_end }} last_tile ;;
    ACTIVATE.QUANTIZE {{ fn }} {{ ds }} {{ oq }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
last_tile:
{% endif %}
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.tail }}.L {{ oq }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR2 1 ; INC LR15 1 ;;
    INC.MODP2 LR8 CR1 7 ;;
    BNE LR8 CR0 check_group ;;
    INC LR9 1 ;;
check_group:
    BEQ LR2 LR13 next_batch ;;
    BNE LR15 LR12 pixel ;;
    BEQ LR8 CR0 group_aligned ;;
    INC LR9 1 ;;
group_aligned:
    SET LR8 CR0 ; SET LR15 CR0 ; B pixel ;;
next_batch:
    {% if (4 * in0_d3) % 128 or in0_d2 % 4 %}
    {% set rest = ((in0_d2 - 1) % 4 + 1) * in0_d3 %}
    {% for i in range(((4*in0_d3 + 127)//128 - rest//128 + 254)//255) %}
    INC LR9 {{ [255, (4*in0_d3 + 127)//128 - rest//128 - 255*i]|min }} ;;
    {% endfor %}
    {% endif %}
    ADD LR9 LR9 {{ cr.batch_skip }} ; SET LR2 CR0 ; SET LR15 CR0 ;;
    SET LR8 CR0 ;;
    BLT.S LR9 LR14 pixel ;;
    HALT ;;
