{# Traverse output rows, gathering the corresponding input column. #}
{% macro chunk(count, mask, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR2 LR3 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if count > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.stride }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if count > 2 %}
    {% if count > 3 %}INC LR8 {{ count - 3 }} ;;{% endif %}
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.stride }} ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; DEC LR8 1 ; BGT.S LR8 CR0 {{ tag }} ;;
    {% endif %}{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if count > 1 %}; ADDBI LRD6 1{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ADD LR3 LR2 {{ cr.stride }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;; DEC LR1 1 ;;
{% for b in range(in0_d0) %}
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;; INC LR15 128 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
    {% if b % 128 %}ADDBI LRD4 {{ b % 128 }} ; INC LR11 {{ b % 128 }} ;;{% endif %}
    {% for x in range(0, b // 128, 255) %}INC LR10 {{ [255,b//128-x]|min }} ;;{% endfor %}
channel_{{ b }}:
    SET LR3 LR10 ;;
    {% for k in range(in0_d2 // 128) %}{{ chunk(128, cr.active, 'full_' ~ b ~ '_' ~ k) }}{% endfor %}
    {% if in0_d2 % 128 %}{{ chunk(in0_d2 % 128, cr.tail, 'tail_' ~ b) }}{% endif %}
    INC LR9 1 ; INC LR13 1 ;;
    {% for x in range(0, in0_d0 // 128, 255) %}INC LR10 {{ [255,in0_d0//128-x]|min }} ;;{% endfor %}
    {% if in0_d0 % 128 %}ADDBI LRD4 {{ in0_d0 % 128 }} ; INC LR11 {{ in0_d0 % 128 }} ;;
    BLT.S LR11 LR15 no_wrap_{{ b }} ;;
    DEC LR11 128 ; INC LR10 1 ; SET LR4 CR0 ;; SET LR5 CR0 ;;
    ADD LR5 LR5 LR11 ;;
no_wrap_{{ b }}:
    {% endif %}
    SET LR2 CR0 ;; INC LR2 64 ;; BLT.S LR13 LR2 no_group_{{ b }} ;;
    SET LR13 CR0 ; SET LR11 CR0 ; SET LR4 CR0 ;; SET LR5 CR0 ;;
    {% if b % 128 %}INC LR11 {{ b%128 }} ; ADDBI LRD4 {{ b%128 }} ;;{% endif %}
    {% set gr = (64 * in0_d0 + 127)//128 %}
    {% for x in range(0, gr, 255) %}INC LR14 {{ [255,gr-x]|min }} ;;{% endfor %}
    SET LR10 LR14 ;;
    {% for x in range(0, b // 128, 255) %}INC LR10 {{ [255,b//128-x]|min }} ;;{% endfor %}
no_group_{{ b }}:
    {% if in0_d1 > 1 %}SET LR2 CR0 ;;{% for x in range(0, in0_d1, 255) %}INC LR2 {{ [255,in0_d1-x]|min }} ;;{% endfor %}
    BLT.S LR9 LR2 channel_{{ b }} ;;{% endif %}
{% endfor %}
    HALT ;;
