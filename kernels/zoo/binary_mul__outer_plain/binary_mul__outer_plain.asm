{# One MULT word per row, row k multiplied and stored in its own word while row k+1 loads. Full blocks store all 128 lanes;
   the last block of each row stores only its active lanes (ds). #}
{% macro row(ds, load, update, branch='') %}
    MULT.VE LR0 {{ cr.top }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1{% if update %} ; {{ update }}{% endif %}{% if branch %} ; {{ branch }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR4 CR0 ; SET LR3 {{ cr.blocks }} ;;
    BEQ LR3 CR1 single ;;
chunk:
    {{ row(cr.ds_pair ~ '.H', true, 'INC LR4 1', 'BLT.S LR4 ' ~ cr.chunk_bound ~ ' chunk') }}
tail:
    {{ row(cr.ds_pair ~ '.L', true, 'SET LR4 CR0', 'BLT.S LR2 ' ~ cr.rows_m1 ~ ' chunk') }}
    HALT ;;
single:
    {{ row(cr.ds_pair ~ '.L', true, '', 'BLT.S LR2 ' ~ cr.rows_m1 ~ ' single') }}
    HALT ;;
