{% macro mac(src, first=false) %}
    MULT.RC.VE LR0 {{src}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD{{'.FIRST' if first else ''}}
{%- endmacro %}
{% macro weight() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; SET LR11 {{cr.out0_d0}} ;;
    DEC LR1 1 ; DEC LR8 1 ;;
batch:
    SET LR9 {{cr.out0_d1}} ;;
token:
    SET LR4 CR0 ; SET LR5 {{cr.tiles}} ;;
    DEC LR4 1 ;;
tile:
    {{ weight() }} ; SET LR2 LR8 ; SET LR6 {{cr.chunks}} ;;
    {{ mac('CR1', true) }} ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 CR0 ; INC LR2 1 ;;
    {{ weight() }} ; DEC LR3 1 ;;
{% if in0_d3 > 1 %}
lane:
    {{ mac('LR3') }} ; INC LR3 1 ; {{ weight() }} ; BLT.S LR3 {{cr.lane_limit}} lane ;;
{% endif %}
    {{ mac('LR3') }} ; INC LR3 1 ; DEC LR6 1 ; BNE LR6 CR1 chunk ;;
    LD.MULT R0 LR1 {{cr.in1}} ; INC LR1 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR10 ; DEC LR5 1 ;;
    INC LR10 1 ; BNE LR5 CR0 tile ;;
    SET LR8 LR2 ; DEC LR9 1 ; BNE LR9 CR1 token ;;
{% if out0_d1 % 256 %}
    SET LR7 {{cr.out_gap}} ;;
pad:
    ACTIVATE.QUANTIZE identity {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR10 ; DEC LR7 1 ;;
    INC LR10 1 ; BNE LR7 CR0 pad ;;
{% endif %}
    DEC LR11 1 ; BNE LR11 CR1 batch ;;
    HALT ;;
